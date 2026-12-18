// © Pexilim
// /robots.txt: everything public may be crawled; the sitemap lists what matters. (Cloudflare adds its content signals.)
export default function robots() {
  return {
    rules: { userAgent: "*", allow: "/", disallow: ["/api/", "/confirm", "/leave", "/survey"] },
    sitemap: "https://www.blinkk.app/sitemap.xml",
  };
}
