// Where the waitlist form posts: the site's own function, which stores the signup and sends the confirmation email.
window.BLINK_WAITLIST_URL = "/api/waitlist"; // the site's own function (api/waitlist.mjs); confirm and leave go to Supabase directly
// Blink for Users' signed download (Cloudflare R2: too big for the site's own assets). Early access starts it at once.
window.BLINK_DOWNLOAD_URL = "https://downloads.blinkk.app/Blink-for-Users.dmg";
window.BLINK_WAITLIST_ACTIONS_URL = "https://wjhvqnynjkljiqdmnyhw.supabase.co/functions/v1/waitlist";
