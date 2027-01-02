import http from "node:http";

const GATEWAY_URL = process.env.AGENTGATEWAY_URL ?? "http://agentgateway.ai.svc.cluster.local:4000";
const ROUTER_API_KEY = process.env.ROUTER_API_KEY;
const DECISIONS_MODEL = process.env.DECISIONS_MODEL ?? "decisions-pool";
const DECISIONS_TIMEOUT_MS = 8000;
const MAX_INPUT_CHARS = 8000;
const SIMPLE_MAX_SCORE = 1;

const LEVELS = [
  { value: 0, label: "trivial" },
  { value: 1, label: "simple" },
  { value: 2, label: "moderate" },
  { value: 3, label: "hard" },
];

const INSTRUCTIONS =
  "Rate how much reasoning the latest message needs. Greetings, acknowledgements and lookups of well-known facts are trivial or simple; multi-step changes, debugging, code design and nuanced analysis are moderate or hard.";

function lastMessageText(body) {
  const input = body?.messages ?? body?.input;
  if (typeof input === "string") {
    return input;
  }
  if (Array.isArray(input) && input.length > 0) {
    const message = input[input.length - 1];
    const content = message?.content ?? message;
    if (typeof content === "string") {
      return content;
    }
    if (Array.isArray(content)) {
      return content
        .map((part) => (typeof part === "string" ? part : part?.text ?? ""))
        .join("\n");
    }
    return JSON.stringify(message ?? {});
  }
  return "";
}

async function scoreComplexity(text) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), DECISIONS_TIMEOUT_MS);
  try {
    const response = await fetch(`${GATEWAY_URL}/v1/decisions`, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        authorization: `Bearer ${ROUTER_API_KEY}`,
      },
      body: JSON.stringify({
        model: DECISIONS_MODEL,
        input: text.slice(0, MAX_INPUT_CHARS),
        questions: [
          {
            type: "score",
            name: "complexity",
            instructions: INSTRUCTIONS,
            levels: LEVELS,
          },
        ],
      }),
      signal: controller.signal,
    });
    if (!response.ok) {
      throw new Error(`decisions responded ${response.status}`);
    }
    const data = await response.json();
    const answer = data?.answers?.find((a) => a?.name === "complexity");
    const score = answer?.score;
    if (typeof score !== "number") {
      throw new Error("decisions returned no complexity score");
    }
    return score;
  } finally {
    clearTimeout(timer);
  }
}

const server = http.createServer(async (request, response) => {
  if (request.method !== "POST") {
    response.writeHead(404).end();
    return;
  }
  try {
    const chunks = [];
    for await (const chunk of request) {
      chunks.push(chunk);
      if (Buffer.concat(chunks).length > 1024 * 1024) {
        response.writeHead(413).end();
        return;
      }
    }
    const body = JSON.parse(Buffer.concat(chunks).toString("utf8") || "{}");
    const score = await scoreComplexity(lastMessageText(body));
    response.writeHead(200, { "content-type": "application/json" });
    response.end(JSON.stringify({ model: score <= SIMPLE_MAX_SCORE ? "simple-pool" : "frontier-pool", score }));
  } catch (error) {
    response.writeHead(500, { "content-type": "application/json" });
    response.end(JSON.stringify({ error: String(error?.message ?? error) }));
  }
});

server.listen(8080);
