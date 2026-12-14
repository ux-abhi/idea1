// © Pexilim
// The daily cron calls this (wrangler.jsonc, worker.js). The handler lives in lib/ so the tests can call it directly.
export { GET } from "@/lib/followup.mjs";
