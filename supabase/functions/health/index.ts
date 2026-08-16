const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
};

Deno.serve((request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders });
  }
  if (request.method !== "GET") {
    return Response.json(
      { error: "method_not_allowed" },
      { status: 405, headers: { ...corsHeaders, Allow: "GET" } },
    );
  }
  return Response.json(
    {
      status: "ok",
      service: "sip-bumil-supabase",
      timestamp: new Date().toISOString(),
    },
    { headers: { ...corsHeaders, "Cache-Control": "no-store" } },
  );
});
