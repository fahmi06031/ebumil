import { createClient } from "npm:@supabase/supabase-js@2.112.2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

type AppRole = "IBU_HAMIL" | "BIDAN" | "ADMIN";
const emailPattern = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

function requiredEnv(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`Server secret ${name} belum dikonfigurasi.`);
  return value;
}

function validRole(value: unknown): value is AppRole {
  return value === "IBU_HAMIL" || value === "BIDAN" || value === "ADMIN";
}

Deno.serve(async (request: Request) => {
  const requestId = crypto.randomUUID();
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: corsHeaders });
  if (request.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  try {
    const authorization = request.headers.get("Authorization");
    if (!authorization) return json({ error: "Sesi pengguna tidak tersedia." }, 401);

    const url = requiredEnv("SUPABASE_URL");
    const anonKey = requiredEnv("SUPABASE_ANON_KEY");
    const serviceRoleKey = requiredEnv("SUPABASE_SERVICE_ROLE_KEY");
    const callerClient = createClient(url, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: callerData, error: callerError } = await callerClient.auth.getUser();
    if (callerError || !callerData.user) return json({ error: "Sesi Supabase tidak valid." }, 401);

    const adminClient = createClient(url, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: callerProfile, error: profileError } = await adminClient
      .from("profiles")
      .select("id,name,role,is_active,deleted_at")
      .eq("id", callerData.user.id)
      .maybeSingle();
    if (profileError) throw profileError;
    if (!callerProfile || callerProfile.role !== "ADMIN" || !callerProfile.is_active || callerProfile.deleted_at) {
      return json({ error: "Hanya admin aktif yang dapat mengelola akun." }, 403);
    }

    const writeAdminAudit = async (
      action: string,
      entityId: string | null,
      description: string,
    ): Promise<void> => {
      const { error: auditError } = await adminClient.from("audit_logs").insert({
        actor_id: callerData.user.id,
        actor_name: callerProfile.name ?? "Admin",
        actor_role: "ADMIN",
        category: "PENGGUNA",
        action,
        entity_type: "profiles",
        entity_id: entityId,
        description,
        request_id: requestId,
        created_by: callerData.user.id,
      });
      if (auditError) {
        console.error("admin-users mandatory audit failed", {
          requestId,
          action,
          code: auditError.code,
        });
        throw new Error("AUDIT_WRITE_FAILED");
      }
    };

    const body = await request.json() as Record<string, unknown>;
    const action = body.action?.toString();
    if (action === "activate-local") {
      const name = body.name?.toString().trim() ?? "";
      const email = body.email?.toString().trim().toLowerCase() ?? "";
      const role = body.role;
      if (name.length < 3 || name.length > 120 || !emailPattern.test(email) || !validRole(role)) {
        return json({ error: "Nama, email, dan peran aktivasi wajib valid." }, 400);
      }
      const redirectTo = Deno.env.get("SUPABASE_ACTIVATION_REDIRECT_URL") ?? undefined;
      const { data: invited, error: inviteError } = await adminClient.auth.admin.inviteUserByEmail(email, {
        data: { name, activation_source: "LOCAL_ACCOUNT" },
        redirectTo,
      });
      if (inviteError || !invited.user) {
        console.error("admin-users activation invite failed", { requestId, code: inviteError?.code });
        const duplicate = inviteError?.code === "email_exists" || inviteError?.code === "user_already_exists";
        return json({ error: duplicate ? "Akun online untuk email ini sudah tersedia." : "Undangan aktivasi belum dapat dikirim." }, duplicate ? 409 : 400);
      }
      const { error: authMetadataError } = await adminClient.auth.admin.updateUserById(invited.user.id, {
        app_metadata: {
          managed_by_admin: true,
          managed_role: role,
          activation_source: "LOCAL_ACCOUNT",
          created_by: callerData.user.id,
        },
      });
      const { error: updateProfileError } = await adminClient.from("profiles").update({
        name,
        email,
        role,
        is_active: true,
        deleted_at: null,
        updated_by: callerData.user.id,
      }).eq("id", invited.user.id);
      if (authMetadataError || updateProfileError) {
        await adminClient.auth.admin.deleteUser(invited.user.id);
        throw authMetadataError ?? updateProfileError;
      }
      await writeAdminAudit(
        "ACTIVATE_LOCAL_ACCOUNT",
        invited.user.id,
        `Admin mengundang aktivasi akun lokal ${role} tanpa memindahkan sandi.`,
      );
      return json({ id: invited.user.id, action: "activation-invited", requestId }, 201);
    }
    if (action === "create") {
      const name = body.name?.toString().trim() ?? "";
      const email = body.email?.toString().trim().toLowerCase() ?? "";
      const password = body.password?.toString() ?? "";
      const role = body.role;
      if (name.length < 3 || name.length > 120 || !emailPattern.test(email) || password.length < 8 || !validRole(role)) {
        return json({ error: "Nama, email, sandi minimal 8 karakter, dan peran wajib valid." }, 400);
      }
      const { data: created, error: createError } = await adminClient.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        user_metadata: { name },
        app_metadata: {
          managed_by_admin: true,
          managed_role: role,
          created_by: callerData.user.id,
        },
      });
      if (createError || !created.user) {
        console.error("admin-users create auth failed", { requestId, code: createError?.code });
        const duplicate = createError?.code === "email_exists" || createError?.code === "user_already_exists";
        return json({ error: duplicate ? "Email sudah digunakan." : "Akun belum dapat dibuat." }, duplicate ? 409 : 400);
      }
      const { error: updateProfileError } = await adminClient.from("profiles").update({
        name,
        email,
        role,
        is_active: true,
        deleted_at: null,
        updated_by: callerData.user.id,
      }).eq("id", created.user.id);
      if (updateProfileError) {
        await adminClient.auth.admin.deleteUser(created.user.id);
        throw updateProfileError;
      }
      await writeAdminAudit(
        "CREATE_ACCOUNT",
        created.user.id,
        `Admin membuat akun ${role}.`,
      );
      return json({ id: created.user.id, action: "created", requestId }, 201);
    }

    const lookupEmail = (body.currentEmail ?? body.email)?.toString().trim().toLowerCase() ?? "";
    const { data: target, error: targetError } = await adminClient
      .from("profiles")
      .select("id,email,role")
      .eq("email", lookupEmail)
      .is("deleted_at", null)
      .maybeSingle();
    if (targetError) throw targetError;
    if (!target) return json({ error: "Akun target tidak ditemukan." }, 404);
    if (target.id === callerData.user.id && action === "delete") {
      return json({ error: "Admin tidak dapat menonaktifkan akun sendiri." }, 409);
    }

    if (action === "update") {
      const name = body.name?.toString().trim() ?? "";
      const email = body.email?.toString().trim().toLowerCase() ?? "";
      const password = body.password?.toString();
      if (!name || !email.includes("@") || !validRole(body.role) || (password != null && password.length < 8)) {
        return json({ error: "Data perubahan akun tidak valid." }, 400);
      }
      const authAttributes = {
        email,
        email_confirm: true,
        user_metadata: { name },
        ...(password ? { password } : {}),
      };
      const { error: updateAuthError } = await adminClient.auth.admin.updateUserById(target.id, authAttributes);
      if (updateAuthError) throw updateAuthError;
      const { error: updateProfileError } = await adminClient.from("profiles").update({
        name,
        email,
        role: body.role,
        updated_by: callerData.user.id,
      }).eq("id", target.id);
      if (updateProfileError) throw updateProfileError;
      await writeAdminAudit(
        "UPDATE_ACCOUNT",
        target.id,
        `Admin memperbarui akun ${body.role}.`,
      );
      return json({ id: target.id, action: "updated", requestId });
    }

    if (action === "delete") {
      const { error: banError } = await adminClient.auth.admin.updateUserById(target.id, {
        ban_duration: "876000h",
      });
      if (banError) throw banError;
      const { error: deactivateError } = await adminClient.from("profiles").update({
        is_active: false,
        deleted_at: new Date().toISOString(),
        updated_by: callerData.user.id,
      }).eq("id", target.id);
      if (deactivateError) throw deactivateError;
      await writeAdminAudit(
        "DEACTIVATE_ACCOUNT",
        target.id,
        `Admin menonaktifkan akun ${target.role}.`,
      );
      return json({ id: target.id, action: "deactivated", requestId });
    }

    return json({ error: "Aksi tidak didukung." }, 400);
  } catch (error) {
    console.error("admin-users unexpected failure", { requestId, error });
    return json({ error: "Operasi akun belum dapat diproses.", requestId }, 500);
  }
});
