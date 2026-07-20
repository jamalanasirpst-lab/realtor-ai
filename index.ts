// ============================================================
// Supabase Edge Function: generate-listing
// ------------------------------------------------------------
// Called by the listing generator UI. Takes an agent's rough
// property notes + structured facts, calls Groq (fast, free-tier,
// no card required) to draft MLS-ready copy, and saves the draft
// to the `properties` table.
//
// The output is ALWAYS treated as a draft — never auto-published —
// per the compliance guardrails in the product spec.
//
// Deploy with:
//   supabase functions deploy generate-listing
// Secrets needed:
//   GROQ_API_KEY  (from console.groq.com — free tier, no card required)
// ============================================================

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const GROQ_API_KEY = Deno.env.get("GROQ_API_KEY")!;
const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const supabase = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY);

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

interface RequestBody {
  agencyId: string;
  agentId: string;
  address: string;
  city: string;
  province: string;
  price?: number;
  bedrooms?: number;
  bathrooms?: number;
  sqft?: number;
  propertyType?: string;
  rawNotes: string;
  tone?: "standard" | "luxury" | "cozy" | "investor";
  brokerageName: string;
  brokerageRegNumber?: string;
}

function buildPrompt(body: RequestBody): string {
  const facts = [
    body.price ? `Price: $${body.price.toLocaleString()}` : null,
    body.bedrooms ? `Bedrooms: ${body.bedrooms}` : null,
    body.bathrooms ? `Bathrooms: ${body.bathrooms}` : null,
    body.sqft ? `Square footage: ${body.sqft}` : null,
    body.propertyType ? `Type: ${body.propertyType}` : null,
  ].filter(Boolean).join("\n");

  const toneGuide: Record<string, string> = {
    standard: "clear, warm, professional",
    luxury: "elevated and evocative, without being overwrought",
    cozy: "warm and homey, emphasizing comfort and lifestyle",
    investor: "direct and numbers-forward, emphasizing yield, condition, and upside",
  };

  return `Write an MLS-ready real estate listing description for the following
Canadian property. Tone: ${toneGuide[body.tone ?? "standard"]}.

Address: ${body.address}, ${body.city}, ${body.province}
${facts}

Agent's rough notes:
${body.rawNotes}

Rules:
- 120-180 words for the main description.
- Do not invent facts (school ratings, exact distances, renovation dates) that
  are not in the notes above.
- Never claim or imply an investment guarantee or use words like "guaranteed
  appreciation."
- After the description, add a line "---" then 3 short social media caption
  variants (under 200 characters each), each on its own line.
- Do not use superlatives you can't support ("best in the city") — ground
  claims in what's actually stated.`;
}

const FALLBACK_MODELS = [
  "llama-3.3-70b-versatile",
  "llama-3.1-8b-instant",
];

async function callModelWithRetry(prompt: string, maxRetries = 2): Promise<string> {
  for (const model of FALLBACK_MODELS) {
    for (let attempt = 0; attempt <= maxRetries; attempt++) {
      const res = await fetch("https://api.groq.com/openai/v1/chat/completions", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${GROQ_API_KEY}`,
        },
        body: JSON.stringify({
          model,
          messages: [{ role: "user", content: prompt }],
        }),
      });

      if (res.ok) {
        const data = await res.json();
        return data.choices?.[0]?.message?.content ?? "";
      }

      if ((res.status === 429 || res.status === 503) && attempt < maxRetries) {
        const errBody = await res.text();
        let waitSeconds = 2 * (attempt + 1);
        try {
          const parsed = JSON.parse(errBody);
          waitSeconds = parsed?.error?.retry_after_seconds ?? waitSeconds;
        } catch { /* use default backoff */ }
        await new Promise((r) => setTimeout(r, waitSeconds * 1000));
        continue;
      }

      // This model is unavailable right now — move on to the next fallback.
      break;
    }
  }
  throw new Error("Groq API error: all fallback models exhausted or unavailable");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS_HEADERS });

  try {
    const body: RequestBody = await req.json();
    if (!body.rawNotes || !body.address) {
      return new Response(JSON.stringify({ error: "address and rawNotes are required" }), {
        status: 400,
        headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
      });
    }

    const rawText = await callModelWithRetry(buildPrompt(body));

    const [description, captionBlock] = rawText.split("---").map((s: string) => s.trim());
    const captions = (captionBlock ?? "")
      .split("\n")
      .map((s: string) => s.trim())
      .filter(Boolean);

    // Compliance line — always appended, never left to the model to remember
    const complianceFooter = body.brokerageRegNumber
      ? `\n\n${body.brokerageName} · Reg. #${body.brokerageRegNumber}`
      : `\n\n${body.brokerageName}`;

    const finalDescription = description + complianceFooter;

    const { data: property, error } = await supabase
      .from("properties")
      .insert({
        agency_id: body.agencyId,
        agent_id: body.agentId,
        address: body.address,
        city: body.city,
        province: body.province,
        price: body.price,
        bedrooms: body.bedrooms,
        bathrooms: body.bathrooms,
        sqft: body.sqft,
        property_type: body.propertyType,
        raw_notes: body.rawNotes,
        ai_description: finalDescription,
        ai_description_status: "draft",
      })
      .select("id")
      .single();

    if (error) throw error;

    return new Response(
      JSON.stringify({
        propertyId: property.id,
        description: finalDescription,
        captions,
        status: "draft",
      }),
      { headers: { ...CORS_HEADERS, "Content-Type": "application/json" } },
    );
  } catch (err) {
    console.error(err);
    return new Response(JSON.stringify({ error: "Internal error" }), {
      status: 500,
      headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
    });
  }
});
