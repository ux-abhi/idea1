// © Pexilim
// /robots.txt: everything public may be crawled; the sitemap lists what matters. (Cloudflare adds its content signals.)
export default function robots() {
  return {
    rules: { userAgent: "*", allow: "/", disallow: ["/api/", "/confirm", "/leave", "/survey"] // /apple-pay stays crawlable so Google sees its noindex },
    sitemap: "https://www.blinkk.app/sitemap.xml",
  };
}
