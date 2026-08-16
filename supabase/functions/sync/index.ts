import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2.112.2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

type AppRole = "IBU_HAMIL" | "BIDAN" | "ADMIN";
type SyncOperation = "UPSERT" | "DELETE";
type EntityConfig = { serverType: string; table: string };

const entities: Record<string, EntityConfig> = {
  user: { serverType: "PROFILE", table: "profiles" },
  pregnancy: { serverType: "PREGNANCY", table: "pregnancy_profiles" },
  assignment: { serverType: "ASSIGNMENT", table: "pregnancy_assignments" },
  appointment: { serverType: "APPOINTMENT", table: "appointments" },
  article: { serverType: "ARTICLE", table: "education_articles" },
  checkup: { serverType: "CHECKUP", table: "checkups" },
  message: { serverType: "CHAT_MESSAGE", table: "chat_messages" },
  notification: { serverType: "NOTIFICATION", table: "notifications" },
  thread: { serverType: "CHAT_THREAD", table: "chat_threads" },
  anc: { serverType: "ANC", table: "anc_schedules" },
  referral: { serverType: "REFERRAL", table: "referrals" },
  postpartum: { serverType: "POSTPARTUM", table: "postpartum_followups" },
  setting: { serverType: "SETTING", table: "app_settings" },
  activity: { serverType: "AUDIT", table: "audit_logs" },
};

const byServerType = Object.fromEntries(
  Object.entries(entities).map(([clientType, config]) => [config.serverType, { clientType, ...config }]),
);

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

function requiredEnv(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`Server secret ${name} belum dikonfigurasi.`);
  return value;
}

function validUuid(value: unknown): value is string {
  return typeof value === "string" &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
}

async function sha256(value: unknown): Promise<string> {
  const bytes = new TextEncoder().encode(JSON.stringify(value));
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest)).map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

async function profileByEmail(admin: SupabaseClient, email: unknown) {
  const normalized = email?.toString().trim().toLowerCase();
  if (!normalized) return null;
  const { data, error } = await admin
    .from("profiles")
    .select("id,email,role,is_active,deleted_at")
    .eq("email", normalized)
    .maybeSingle();
  if (error) throw error;
  return data;
}

async function profileEmail(admin: SupabaseClient, id: unknown): Promise<string | null> {
  if (!validUuid(id)) return null;
  const { data, error } = await admin.from("profiles").select("email").eq("id", id).maybeSingle();
  if (error) throw error;
  return data?.email ?? null;
}

async function profileSummary(admin: SupabaseClient, id: unknown) {
  if (!validUuid(id)) return null;
  const { data, error } = await admin
    .from("profiles")
    .select("email,name,role")
    .eq("id", id)
    .maybeSingle();
  if (error) throw error;
  return data;
}

async function activePregnancy(admin: SupabaseClient, motherId: string) {
  const { data, error } = await admin.from("pregnancy_profiles").select("id")
    .eq("mother_id", motherId).eq("status", "AKTIF").is("deleted_at", null).maybeSingle();
  if (error) throw error;
  return data;
}

async function pregnancyOwner(admin: SupabaseClient, pregnancyId: unknown) {
  if (!validUuid(pregnancyId)) return null;
  const { data, error } = await admin.from("pregnancy_profiles").select("mother_id")
    .eq("id", pregnancyId).maybeSingle();
  if (error) throw error;
  return data ? profileSummary(admin, data.mother_id) : null;
}

async function entityId(
  admin: SupabaseClient,
  clientType: string,
  entityKey: unknown,
  payload: Record<string, unknown>,
): Promise<string | null> {
  if (clientType === "user") return (await profileByEmail(admin, payload.email))?.id ?? null;
  const suffix = entityKey?.toString().split(":").at(-1);
  return validUuid(suffix) ? suffix : null;
}

async function ensureChatThread(
  caller: SupabaseClient,
  admin: SupabaseClient,
  senderId: string,
  receiverId: string,
  actorId: string,
): Promise<string> {
  const { data: participants, error: participantError } = await admin
    .from("profiles")
    .select("id,role")
    .in("id", [senderId, receiverId]);
  if (participantError) throw participantError;
  const mother = participants?.find((item) => item.role === "IBU_HAMIL");
  const midwife = participants?.find((item) => item.role === "BIDAN");
  if (!mother || !midwife) throw new Error("INVALID_CHAT_PARTICIPANTS");

  const { data: existing, error: existingError } = await caller
    .from("chat_threads")
    .select("id")
    .eq("mother_id", mother.id)
    .eq("midwife_id", midwife.id)
    .is("deleted_at", null)
    .maybeSingle();
  if (existingError) throw existingError;
  if (existing) return existing.id;

  const { data: inserted, error: insertError } = await caller
    .from("chat_threads")
    .insert({
      mother_id: mother.id,
      midwife_id: midwife.id,
      is_active: true,
      created_by: actorId,
      updated_by: actorId,
    })
    .select("id")
    .single();
  if (insertError || !inserted) throw insertError ?? new Error("CHAT_THREAD_NOT_CREATED");
  return inserted.id;
}

async function mutationFor(
  caller: SupabaseClient,
  admin: SupabaseClient,
  clientType: string,
  payload: Record<string, unknown>,
  actorId: string,
): Promise<Record<string, unknown>> {
  if (clientType === "user") {
    const profileMutation: Record<string, unknown> = { name: payload.name, updated_by: actorId };
    if (Object.hasOwn(payload, "phone")) profileMutation.phone = payload.phone;
    return profileMutation;
  }
  if (clientType === "article") {
    return {
      title: payload.title,
      summary: payload.summary,
      content: payload.content,
      trimester: payload.trimester,
      author: payload.author,
      published_at: payload.publishedAt,
      is_active: payload.isActive ?? true,
      updated_by: actorId,
    };
  }

  if (clientType === "setting") {
    return { key: payload.key, value: payload.value, value_type: payload.valueType ?? "STRING", updated_by: actorId };
  }

  const mother = await profileByEmail(admin, payload.motherEmail);
  const midwife = await profileByEmail(admin, payload.midwifeEmail);
  if (clientType === "pregnancy") {
    if (!mother) throw new Error("PREGNANCY_OWNER_NOT_FOUND");
    return {
      mother_id: mother.id, due_date: payload.dueDate,
      gestational_weeks: payload.gestationalWeeks, risk_level: payload.riskLevel ?? "BELUM_DINILAI",
      status: payload.status ?? "AKTIF", completed_at: payload.completedAt ?? null,
      delivery_outcome: payload.deliveryOutcome ?? null, postpartum_status: payload.postpartumStatus ?? null,
      is_active: payload.isActive ?? true, updated_by: actorId,
    };
  }
  if (clientType === "assignment") {
    if (!mother || !midwife) throw new Error("ASSIGNMENT_PARTICIPANT_NOT_FOUND");
    const pregnancy = await activePregnancy(admin, mother.id);
    if (!pregnancy) throw new Error("ACTIVE_PREGNANCY_NOT_FOUND");
    return { pregnancy_id: pregnancy.id, midwife_id: midwife.id,
      assigned_at: payload.assignedAt, ended_at: payload.endedAt ?? null,
      status: payload.status ?? "AKTIF", updated_by: actorId };
  }
  if (clientType === "notification") {
    const owner = await profileByEmail(admin, payload.userEmail);
    if (!owner) throw new Error("NOTIFICATION_OWNER_NOT_FOUND");
    return { user_id: owner.id, type: payload.type ?? "SYSTEM", title: payload.title,
      message: payload.message, is_read: payload.isRead ?? false,
      read_at: payload.isRead ? (payload.readAt ?? new Date().toISOString()) : null,
      updated_by: actorId };
  }
  if (clientType === "thread") {
    if (!mother || !midwife) throw new Error("CHAT_PARTICIPANT_NOT_FOUND");
    return { mother_id: mother.id, midwife_id: midwife.id,
      is_active: payload.isActive ?? true, updated_by: actorId };
  }
  if (clientType === "appointment") {
    if (!mother || !midwife) throw new Error("APPOINTMENT_PARTICIPANT_NOT_FOUND");
    return {
      mother_id: mother.id,
      midwife_id: midwife.id,
      requested_at: payload.requestedAt,
      end_at: payload.endAt ?? null,
      purpose: payload.purpose,
      status: payload.status ?? "PENDING",
      cancellation_reason: payload.cancellationReason ?? null,
      is_active: payload.isActive ?? true,
      updated_by: actorId,
    };
  }
  if (clientType === "checkup") {
    if (!mother || !midwife) throw new Error("CHECKUP_PARTICIPANT_NOT_FOUND");
    return {
      mother_id: mother.id,
      midwife_id: midwife.id,
      pregnancy_id: payload.pregnancyId ?? null,
      checked_at: payload.checkedAt,
      gestational_weeks: payload.gestationalWeeks,
      status: payload.status ?? "TERCATAT",
      notes: payload.notes ?? null,
      correction_reason: payload.correctionReason ?? null,
      revision_of_id: validUuid(payload.revisionOfRemoteId) ? payload.revisionOfRemoteId : null,
      revision_number: payload.revisionNumber ?? 1,
      superseded_at: payload.supersededAt ?? null,
      is_active: payload.isActive ?? true,
      updated_by: actorId,
    };
  }
  if (clientType === "anc") {
    if (!mother || !midwife) throw new Error("ANC_PARTICIPANT_NOT_FOUND");
    const { data: pregnancy, error: pregnancyError } = await admin
      .from("pregnancy_profiles")
      .select("id")
      .eq("mother_id", mother.id)
      .eq("status", "AKTIF")
      .is("deleted_at", null)
      .maybeSingle();
    if (pregnancyError || !pregnancy) throw pregnancyError ?? new Error("ACTIVE_PREGNANCY_NOT_FOUND");
    return {
      pregnancy_id: pregnancy.id,
      mother_id: mother.id,
      midwife_id: midwife.id,
      scheduled_at: payload.scheduledAt,
      label: payload.label,
      status: payload.status ?? "DIJADWALKAN",
      notes: payload.notes ?? null,
      completed_at: payload.completedAt ?? null,
      is_active: payload.isActive ?? true,
      updated_by: actorId,
    };
  }
  if (clientType === "referral") {
    if (!mother || !midwife) throw new Error("REFERRAL_PARTICIPANT_NOT_FOUND");
    return {
      mother_id: mother.id,
      midwife_id: midwife.id,
      referred_at: payload.referredAt,
      destination_facility: payload.destinationFacility,
      reason: payload.reason,
      priority: payload.priority,
      notes: payload.notes ?? null,
      status: payload.status ?? "DRAFT",
      completed_at: payload.completedAt ?? null,
      is_active: payload.isActive ?? true,
      updated_by: actorId,
    };
  }
  if (clientType === "postpartum") {
    if (!mother || !midwife) throw new Error("POSTPARTUM_PARTICIPANT_NOT_FOUND");
    const pregnancy = await activePregnancy(admin, mother.id);
    if (!pregnancy) throw new Error("ACTIVE_PREGNANCY_NOT_FOUND");
    return { pregnancy_id: pregnancy.id, mother_id: mother.id, midwife_id: midwife.id,
      scheduled_at: payload.scheduledAt, completed_at: payload.completedAt ?? null,
      mother_status: payload.motherStatus ?? null, notes: payload.notes ?? null,
      status: payload.status ?? "DIJADWALKAN", is_active: payload.isActive ?? true,
      updated_by: actorId };
  }
  if (clientType === "message") {
    const sender = await profileByEmail(admin, payload.senderEmail);
    const receiver = await profileByEmail(admin, payload.receiverEmail);
    if (!sender || !receiver) throw new Error("MESSAGE_PARTICIPANT_NOT_FOUND");
    const threadId = await ensureChatThread(caller, admin, sender.id, receiver.id, actorId);
    return {
      thread_id: threadId,
      sender_id: sender.id,
      receiver_id: receiver.id,
      body: payload.body,
      message_type: payload.messageType ?? "TEXT",
      status: payload.status === "READ" ? "READ" : payload.status === "DELIVERED" ? "DELIVERED" : "SENT",
      client_message_id: payload.clientMessageId ?? null,
      delivered_at: payload.deliveredAt ?? null,
      read_at: payload.readAt ?? null,
      updated_by: actorId,
    };
  }
  throw new Error("CLIENT_AUDIT_WRITE_FORBIDDEN");
}

async function toClientPayload(
  admin: SupabaseClient,
  clientType: string,
  row: Record<string, unknown>,
): Promise<Record<string, unknown>> {
  if (clientType === "user") {
    return {
      name: row.name,
      email: row.email,
      role: row.role,
      village: row.village,
      phone: row.phone,
      isActive: row.is_active,
      deletedAt: row.deleted_at,
    };
  }
  if (clientType === "article") {
    return {
      title: row.title,
      summary: row.summary,
      content: row.content,
      trimester: row.trimester,
      author: row.author,
      publishedAt: row.published_at,
      isActive: row.is_active,
      deletedAt: row.deleted_at,
    };
  }
  if (clientType === "activity") {
    return {
      actorEmail: await profileEmail(admin, row.actor_id),
      actorName: row.actor_name,
      actorRole: row.actor_role,
      category: row.category,
      action: row.action,
      description: row.description,
      occurredAt: row.occurred_at,
    };
  }
  if (clientType === "setting") {
    return { key: row.key, value: row.value, valueType: row.value_type, deletedAt: row.deleted_at };
  }
  if (clientType === "notification") {
    const owner = await profileSummary(admin, row.user_id);
    return { userEmail: owner?.email, userName: owner?.name, userRole: owner?.role,
      type: row.type, title: row.title, message: row.message,
      isRead: row.is_read, readAt: row.read_at, deletedAt: row.deleted_at };
  }
  if (clientType === "message") {
    const sender = await profileSummary(admin, row.sender_id);
    const receiver = await profileSummary(admin, row.receiver_id);
    return {
      senderEmail: sender?.email,
      senderName: sender?.name,
      senderRole: sender?.role,
      receiverEmail: receiver?.email,
      receiverName: receiver?.name,
      receiverRole: receiver?.role,
      body: row.body,
      messageType: row.message_type,
      status: row.status,
      clientMessageId: row.client_message_id,
      sentAt: row.sent_at,
      deliveredAt: row.delivered_at,
      readAt: row.read_at,
      deletedAt: row.deleted_at,
    };
  }
  const mother = await profileSummary(admin, row.mother_id);
  const midwife = await profileSummary(admin, row.midwife_id);
  const common = {
    motherEmail: mother?.email,
    motherName: mother?.name,
    midwifeEmail: midwife?.email,
    midwifeName: midwife?.name,
    isActive: row.is_active,
    deletedAt: row.deleted_at,
  };
  if (clientType === "pregnancy") {
    return { motherEmail: mother?.email, motherName: mother?.name,
      dueDate: row.due_date, gestationalWeeks: row.gestational_weeks,
      riskLevel: row.risk_level, status: row.status, completedAt: row.completed_at,
      deliveryOutcome: row.delivery_outcome, postpartumStatus: row.postpartum_status,
      isActive: row.is_active, deletedAt: row.deleted_at };
  }
  if (clientType === "assignment") {
    const owner = await pregnancyOwner(admin, row.pregnancy_id);
    return { motherEmail: owner?.email, motherName: owner?.name,
      midwifeEmail: midwife?.email, midwifeName: midwife?.name,
      assignedAt: row.assigned_at, endedAt: row.ended_at,
      status: row.status, deletedAt: row.deleted_at };
  }
  if (clientType === "thread") return common;
  if (clientType === "appointment") {
    return {
      ...common,
      requestedAt: row.requested_at,
      endAt: row.end_at,
      purpose: row.purpose,
      status: row.status,
      cancellationReason: row.cancellation_reason,
    };
  }
  if (clientType === "checkup") {
    return {
      ...common,
      checkedAt: row.checked_at,
      gestationalWeeks: row.gestational_weeks,
      status: row.status,
      notes: row.notes,
      correctionReason: row.correction_reason,
      revisionOfRemoteId: row.revision_of_id,
      revisionNumber: row.revision_number,
      supersededAt: row.superseded_at,
    };
  }
  if (clientType === "anc") {
    return {
      ...common,
      scheduledAt: row.scheduled_at,
      label: row.label,
      status: row.status,
      notes: row.notes,
      completedAt: row.completed_at,
    };
  }
  if (clientType === "postpartum") {
    return { ...common, scheduledAt: row.scheduled_at, completedAt: row.completed_at,
      motherStatus: row.mother_status, notes: row.notes, status: row.status };
  }
  return {
    ...common,
    referredAt: row.referred_at,
    destinationFacility: row.destination_facility,
    reason: row.reason,
    priority: row.priority,
    notes: row.notes,
    status: row.status,
    completedAt: row.completed_at,
  };
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: corsHeaders });
  if (request.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  try {
    const authorization = request.headers.get("Authorization");
    if (!authorization) return json({ error: "Sesi pengguna tidak tersedia." }, 401);
    const url = requiredEnv("SUPABASE_URL");
    const anonKey = requiredEnv("SUPABASE_ANON_KEY");
    const serviceRoleKey = requiredEnv("SUPABASE_SERVICE_ROLE_KEY");
    const caller = createClient(url, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const admin = createClient(url, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await caller.auth.getUser();
    if (authError || !authData.user) return json({ error: "Sesi Supabase tidak valid." }, 401);
    const actorId = authData.user.id;
    const { data: profile, error: profileError } = await admin
      .from("profiles")
      .select("id,role,is_active,deleted_at")
      .eq("id", actorId)
      .maybeSingle();
    if (profileError) throw profileError;
    if (!profile || !profile.is_active || profile.deleted_at) return json({ error: "Akun tidak aktif." }, 403);
    const role = profile.role as AppRole;

    const body = await request.json() as Record<string, unknown>;
    const action = body.action?.toString();
    if (action === "health") return json({ status: "ok", role });
    const deviceIdentifier = body.deviceIdentifier?.toString();
    if (!deviceIdentifier || deviceIdentifier.length < 8 || deviceIdentifier.length > 200) {
      return json({ error: "Identitas perangkat tidak valid." }, 400);
    }
    const { data: device, error: deviceError } = await admin
      .from("user_devices")
      .upsert({
        user_id: actorId,
        device_identifier: deviceIdentifier,
        platform: "OTHER",
        last_seen_at: new Date().toISOString(),
        is_active: true,
        created_by: actorId,
        updated_by: actorId,
      }, { onConflict: "user_id,device_identifier" })
      .select("id")
      .single();
    if (deviceError || !device) throw deviceError ?? new Error("DEVICE_REGISTRATION_FAILED");

    if (action === "push") {
      const operations = Array.isArray(body.operations) ? body.operations.slice(0, 200) : [];
      const results: Record<string, unknown>[] = [];
      for (const raw of operations) {
        const operation = raw as Record<string, unknown>;
        const operationId = operation.operationId?.toString();
        const clientType = operation.entityType?.toString() ?? "";
        const config = entities[clientType];
        const payload = (operation.payload ?? {}) as Record<string, unknown>;
        if (!validUuid(operationId) || !config || (operation.operation !== "UPSERT" && operation.operation !== "DELETE")) {
          results.push({ operationId, status: "INVALID" });
          continue;
        }
        const operationHash = await sha256(operation);
        const { data: remembered, error: rememberedError } = await admin
          .from("sync_operations")
          .select("operation_hash,result")
          .eq("id", operationId)
          .maybeSingle();
        if (rememberedError) throw rememberedError;
        if (remembered) {
          results.push(
            remembered.operation_hash === operationHash
              ? remembered.result
              : { operationId, status: "INVALID", errorCode: "IDEMPOTENCY_MISMATCH" },
          );
          continue;
        }

        const id = await entityId(admin, clientType, operation.entityKey, payload);
        if (!id) {
          results.push({ operationId, status: "INVALID", errorCode: "ENTITY_ID_INVALID" });
          continue;
        }
        let result: Record<string, unknown>;
        try {
          if (clientType === "activity") throw new Error("CLIENT_AUDIT_WRITE_FORBIDDEN");
          const { data: existing, error: existingError } = await caller
            .from(config.table)
            .select("*")
            .eq("id", id)
            .maybeSingle();
          if (existingError) throw existingError;
          const serverVersion = Number(existing?.version ?? 0);
          const baseVersion = Number(operation.baseVersion ?? 0);
          if (existing && baseVersion !== serverVersion) {
            result = {
              operationId,
              status: "CONFLICT",
              serverVersion,
              serverPayload: await toClientPayload(admin, clientType, existing),
            };
          } else {
            const mode = operation.operation as SyncOperation;
            let saved: Record<string, unknown> | null = null;
            if (mode === "DELETE") {
              if (!existing) throw new Error("ENTITY_NOT_VISIBLE");
              const { data, error } = await caller
                .from(config.table)
                .update({ deleted_at: new Date().toISOString(), updated_by: actorId })
                .eq("id", id)
                .select("*")
                .single();
              if (error) throw error;
              saved = data;
            } else {
              const mutation = await mutationFor(caller, admin, clientType, payload, actorId);
              if (existing) {
                const { data, error } = await caller
                  .from(config.table)
                  .update(mutation)
                  .eq("id", id)
                  .select("*")
                  .single();
                if (error) throw error;
                saved = data;
              } else {
                if (clientType === "user") throw new Error("PROFILE_INSERT_REQUIRES_AUTH");
                const { data, error } = await caller
                  .from(config.table)
                  .insert({ ...mutation, id, created_by: actorId })
                  .select("*")
                  .single();
                if (error) throw error;
                saved = data;
              }
            }
            result = {
              operationId,
              status: "APPLIED",
              serverVersion: Number(saved?.version ?? serverVersion + 1),
              serverPayload: saved ? await toClientPayload(admin, clientType, saved) : null,
            };
          }
        } catch (error) {
          console.error("sync operation rejected", {
            operationId,
            clientType,
            code: (error as { code?: string }).code,
          });
          result = {
            operationId,
            status: "FORBIDDEN",
            errorCode: (error as { code?: string }).code ?? "POLICY_REJECTED",
          };
        }

        const ledgerStatus = result.status === "APPLIED"
          ? "APPLIED"
          : result.status === "CONFLICT"
          ? "CONFLICT"
          : "FAILED";
        const { error: ledgerError } = await admin.from("sync_operations").insert({
          id: operationId,
          user_id: actorId,
          device_id: device.id,
          entity_type: config.serverType,
          entity_id: id,
          operation: operation.operation,
          payload,
          base_version: Number(operation.baseVersion ?? 0),
          server_version: result.serverVersion ?? null,
          status: ledgerStatus,
          error_code: result.errorCode ?? null,
          processed_at: new Date().toISOString(),
          created_by: actorId,
          updated_by: actorId,
          operation_hash: operationHash,
          result,
        });
        if (ledgerError) throw ledgerError;
        results.push(result);
      }
      return json({ results });
    }

    if (action === "pull") {
      const cursor = Math.max(0, Number(body.cursor ?? 0));
      const { data: changes, error: changesError } = await admin
        .from("sync_change_log")
        .select("sequence,entity_type,entity_id,operation,row_data")
        .gt("sequence", cursor)
        .order("sequence", { ascending: true })
        .limit(200);
      if (changesError) throw changesError;
      const visible: Record<string, unknown>[] = [];
      for (const change of changes ?? []) {
        const config = byServerType[change.entity_type];
        if (!config) continue;
        const { data: allowed, error: allowedError } = await caller
          .from(config.table)
          .select("id")
          .eq("id", change.entity_id)
          .maybeSingle();
        if (allowedError) throw allowedError;
        if (!allowed) continue;
        const row = change.row_data as Record<string, unknown>;
        visible.push({
          cursor: change.sequence,
          entityType: config.clientType,
          entityKey: `${config.clientType}:${change.entity_id}`,
          payload: await toClientPayload(admin, config.clientType, row),
          version: Number(row.version ?? 1),
          updatedAt: row.updated_at ?? row.occurred_at ?? row.created_at,
          deletedAt: change.operation === "DELETE" ? row.deleted_at ?? new Date().toISOString() : null,
        });
      }
      const nextCursor = changes?.length ? Number(changes.at(-1).sequence) : cursor;
      return json({ cursor: nextCursor, hasMore: (changes?.length ?? 0) === 200, changes: visible });
    }
    return json({ error: "Aksi sinkronisasi tidak didukung." }, 400);
  } catch (error) {
    console.error("sync failed", { message: (error as Error).message });
    return json({ error: "Sinkronisasi server belum dapat diproses." }, 500);
  }
});
