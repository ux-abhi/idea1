// © Pexilim
// /sitemap.xml: the pages worth finding. Confirm, leave and survey pages stay out (noindex).
const BASE = "https://www.blinkk.app";

export default function sitemap() {
  return [
    { url: `${BASE}/`, changeFrequency: "weekly", priority: 1 },
    { url: `${BASE}/install`, changeFrequency: "monthly", priority: 0.8 },
    { url: `${BASE}/docs`, changeFrequency: "monthly", priority: 0.7 },
    { url: `${BASE}/shortcuts`, changeFrequency: "monthly", priority: 0.6 },
    { url: `${BASE}/privacy`, changeFrequency: "monthly", priority: 0.4 },
    { url: `${BASE}/terms`, changeFrequency: "yearly", priority: 0.2 },
  ];
}
