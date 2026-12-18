// © Pexilim
import { connection } from "next/server";

export const metadata = {
  metadataBase: new URL("https://www.blinkk.app"),
  referrer: "no-referrer",
  applicationName: "Blink",
  // Google ignores keywords; Bing and smaller engines still read them. Descriptive only: Blink isn't made by Apple.
  keywords: ["Mac notch app", "MacBook notch", "notch utility for Mac", "Dynamic Island for Mac", "Mac productivity app",
    "menu bar app", "habit tracker for Mac", "focus timer for Mac", "clipboard history Mac", "Apple Reminders", "Apple Notes"],
  openGraph: { siteName: "Blink", type: "website", locale: "en_US" },
  twitter: { card: "summary_large_image" },
  icons: { icon: "/assets/favicon.png", apple: "/assets/apple-touch-icon.png" },
};

export const viewport = { themeColor: "#FFFFFF" };

export default async function RootLayout({ children }) {
  // Rendered per request, so each page gets the fresh CSP nonce from proxy.js.
  await connection();
  return (
    // intro-gate.js adds a class to <html> before the first paint; that's expected, not a mismatch.
    <html lang="en" suppressHydrationWarning>
      <head>
        <link rel="stylesheet" href="/css/fonts.css" />
        <link rel="stylesheet" href="/css/site.css" />
        <script src="/js/intro-gate.js" />
      </head>
      <body>
        <a className="skip" href="#main">Skip to content</a>
        {children}
        {/* Looks like Buy Me a Coffee's button; their widget loads only when it's clicked (js/coffee.js). */}
        <a className="coffee-fab" id="coffee-fab" href="https://buymeacoffee.com/uxabhi" data-coffee aria-label="Buy me a coffee">
          <span aria-hidden="true">☕</span>
        </a>
        <script type="module" src="/js/coffee.js" />
      </body>
    </html>
  );
}
