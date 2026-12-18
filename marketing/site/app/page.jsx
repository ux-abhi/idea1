// © Pexilim
import { preload } from "react-dom";
import SiteHeader from "@/components/SiteHeader";
import SiteFooter from "@/components/SiteFooter";
import PageScripts from "@/components/PageScripts";

export const metadata = {
  title: "Blink: the free MacBook notch app for your day",
  description: "Blink turns your MacBook's notch into a Dynamic Island for Mac: your next meeting, to-dos, notes, habits, weather, music and a focus timer, one glance up. Free, and saved in Apple Reminders, Notes and Calendar.",
  alternates: { canonical: "/" },
  openGraph: {
    title: "Blink: the free MacBook notch app for your day",
    description: "Your next meeting, to-dos, notes, habits and a focus timer in your MacBook's notch. Free, by Pexilim.",
    images: ["/assets/blink-film-poster.jpg"],
  },
};

// What search engines read about the app (schema.org). Only true facts: free, macOS 26, by Pexilim.
const APP_JSON_LD = JSON.stringify({
  "@context": "https://schema.org",
  "@type": "SoftwareApplication",
  name: "Blink",
  alternateName: "Blink for Mac",
  description: "A notch app for MacBook: your next meeting, to-dos, notes, habits, weather, music and a focus timer in the notch.",
  applicationCategory: "ProductivityApplication",
  applicationSubCategory: "Utilities",
  operatingSystem: "macOS 26",
  url: "https://www.blinkk.app/",
  image: "https://www.blinkk.app/assets/blink-film-poster.jpg",
  offers: { "@type": "Offer", price: "0", priceCurrency: "USD" },
  publisher: { "@type": "Organization", name: "Pexilim", url: "https://www.blinkk.app/" },
});

export default function Home() {
  preload("/assets/eyes-idle.png", { as: "image" });
  preload("/assets/fonts/bricolage-latin.woff2", { as: "font", type: "font/woff2", crossOrigin: "anonymous" });
  return (
    <>

      <svg width="0" height="0" style={{ position: 'absolute' }} aria-hidden="true" focusable="false">
        <symbol id="i-doc" viewBox="0 0 24 24"><path d="M7 3h7l5 5v13H7z" /><path d="M14 3v5h5M10 13h6M10 17h6" /></symbol>
        <symbol id="i-link" viewBox="0 0 24 24"><path d="M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1" /><path d="M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1" /></symbol>
        <symbol id="i-file" viewBox="0 0 24 24"><path d="M6 3h8l4 4v14H6z" /><path d="M9 14h6M9 17h4" /></symbol>
        <symbol id="i-note" viewBox="0 0 24 24"><rect x="5" y="3" width="14" height="18" rx="3" /><path d="M9 8h6M9 12h6M9 16h3" /></symbol>
        <symbol id="i-check" viewBox="0 0 24 24"><circle cx="12" cy="12" r="9" /><path d="m8 12 3 3 5-6" /></symbol>
        <symbol id="i-bell" viewBox="0 0 24 24"><path d="M6 17V11a6 6 0 0 1 12 0v6l1.5 2h-15z" /><path d="M10 21h4" /></symbol>
        <symbol id="i-search" viewBox="0 0 24 24"><circle cx="11" cy="11" r="6.5" /><path d="m16 16 4.5 4.5" /></symbol>
        <symbol id="i-key" viewBox="0 0 24 24"><circle cx="8" cy="15" r="4.5" /><path d="m11.2 11.8 8.3-8.3M16.5 6.5l2.5 2.5M14 9l2 2" /></symbol>
        <symbol id="i-lock" viewBox="0 0 24 24"><rect x="5" y="10.5" width="14" height="10" rx="2.5" /><path d="M8 10.5V8a4 4 0 0 1 8 0v2.5" /></symbol>
        <symbol id="i-off" viewBox="0 0 24 24"><path d="M3 12s3.5-6.5 9-6.5S21 12 21 12s-3.5 6.5-9 6.5S3 12 3 12z" /><circle cx="12" cy="12" r="2.8" /><path d="M4 20 20 4" /></symbol>
        <symbol id="i-mac" viewBox="0 0 24 24"><rect x="4" y="5" width="16" height="11" rx="1.5" /><path d="M2 19h20" /></symbol>
        <symbol id="i-mail" viewBox="0 0 24 24"><rect x="3.5" y="5.5" width="17" height="13" rx="2.5" /><path d="m4.5 7 7.5 6 7.5-6" /></symbol>
      </svg>

      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: APP_JSON_LD }} />
      <SiteHeader home />

      {/* Welcome: a black screen that, as you scroll, shrinks into the notch above (main.js). Decorative; the hero says the same. */}
      <div className="intro" id="intro" aria-hidden="true">
        <div className="intro-words">
          <p className="intro-hi"><span className="intro-hi-words">Welcome to</span><span className="intro-eyes"><span className="eyes-look"><img src="/assets/eyes-idle.png" alt="" width="320" height="160" /></span></span></p>
          <p className="intro-name">Blink</p>
          <p className="intro-what">A personal assistant that lives in your MacBook's notch.</p>
        </div>
        <p className="intro-scroll">Scroll to continue<svg viewBox="0 0 24 24"><path d="m6 9 6 6 6-6" /></svg></p>
      </div>

      <main id="main">

        {/* Hero (light) */}
        <section className="hero light" aria-labelledby="hero-title">
          <div className="wrap hero-head">
            <h1 id="hero-title" className="hero-in">Your day, one <mark className="hl">glance&nbsp;up.</mark></h1>
            <p className="lede hero-in">Blink lives in your MacBook's notch. Your next meeting, your to-dos, notes and habits are <mark className="hl soft">right where you already look</mark>.</p>
            <div className="cta-row hero-in">
              <a className="btn" href="#waitlist">Get early access</a>
              <a className="btn ghost" href="#film" data-play-film>Watch the film</a>
            </div>
            <p className="cta-note hero-in">For MacBooks with a notch, on macOS 26. Free during early access.</p>
          </div>

          <div className="wrap">
            <figure className="mac" id="hero-mac">
              <div className="bezel">
                <div className="screen">
                  <div className="menubar" aria-hidden="true"><span><b>Notes</b><span>File</span><span>Edit</span><span>View</span><span>Window</span></span><span>Tue 13 Oct&nbsp;&nbsp;09:20</span></div>
                  <div className="desk-win" aria-hidden="true"></div>
                  <div className="notch" id="hero-notch">
                    <div className="eyes-slot" aria-hidden="true"><div className="eyes-look"><img src="/assets/eyes-idle.png" alt="" width="320" height="160" /></div></div>
                    <div className="notch-body">
                      <div className="moment">
                        <div className="notch-label"><i className="m-dot"></i><span className="m-kind">Next up</span><span className="m-when">in 10 min</span></div>
                        <div className="notch-q">Design review with Sam</div>
                        <div className="notch-a">Google Meet, with Sam and Priya. Your notes from last week are in Notes.</div>
                        <div className="m-acts"><span className="m-act">Join</span><span className="m-act alt">Later</span></div>
                      </div>
                    </div>
                  </div>
                  <div className="screen-keys" aria-hidden="true"><kbd>⌃</kbd><kbd>⌥</kbd><kbd>Space</kbd></div>
                </div>
              </div>
              <div className="base" aria-hidden="true"></div>
              <figcaption className="sr-only">A MacBook screen. Blink's eyes sit in the notch, which opens to show what matters right now: the next meeting, a reminder, what's playing, a habit and a timer.</figcaption>
            </figure>
            <div className="moments" id="hero-moments" role="group" aria-label="Show a moment in the notch"></div>
          </div>
        </section>

        {/* Film (dark) */}
        <section id="film" className="band dark" aria-labelledby="film-title">
          <div className="wrap">
            <div className="head">
              <h2 id="film-title">Make it yours, in 60 seconds.</h2>
              <p className="sub">Pick the eyes, choose the widgets, and spend a day with Blink. With sound.</p>
            </div>
            <div className="film-frame">
              <video id="film-video" preload="none" playsInline poster="/assets/blink-film-poster.jpg" width="1280" height="720" aria-label="Blink film, 60 seconds, with music">
                <source src="/assets/blink-film.mp4" type="video/mp4" />
              </video>
              <button className="play" type="button" id="film-play">
                <span className="disc"><svg viewBox="0 0 24 24" aria-hidden="true"><path fill="#fff" d="M6 4.5v15a1 1 0 0 0 1.5.86l12.5-7.5a1 1 0 0 0 0-1.72L7.5 3.64A1 1 0 0 0 6 4.5z" /></svg></span>
                <span>Play the film</span>
              </button>
            </div>
          </div>
        </section>

        {/* Everyday bento (mist): five tiles, one demo each */}
        <section id="features" className="mist" aria-labelledby="features-title">
          <div className="wrap">
            <div className="head">
              <h2 id="features-title">A lot of help in a small notch.</h2>
              <p className="sub">The things you'll reach for every day. Each tile is a working demo, so go ahead and click.</p>
            </div>

            <div className="bento">

              {/* Ask: wide, dark */}
              <article className="tile dark t-ask" id="ask" aria-labelledby="ask-title">
                <div className="tile-text">
                  <h3 id="ask-title">Ask anything.</h3>
                  <p>Press <kbd>⌃⌥Space</kbd> in any app and type. Blink answers in the notch.</p>
                  <div className="models" role="group" aria-label="Where answers come from (demo)">
                    <button className="model" type="button" aria-pressed="true" data-note="Groq, with your own free key. Fast, and it costs nothing.">Groq <small>Free</small></button>
                    <button className="model" type="button" aria-pressed="false" data-note="Apple's model on this Mac. Nothing you ask leaves it.">This Mac</button>
                  </div>
                  <p className="model-note" id="model-note" aria-live="polite">Groq, with your own free key. Fast, and it costs nothing.</p>
                </div>
                <div className="tile-demo" id="ask-mock">
                  <div className="chat">
                    <div className="chat-top"><img src="/assets/eyes-idle.png" alt="" width="56" height="28" /></div>
                    <div className="bubble-q">How long do I have before the design review?</div>
                    <div className="bubble-a">Ten minutes. It's on Google Meet with Sam and Priya, and your to-do “Send the deck” is still open.</div>
                    <div className="m-acts" aria-hidden="true"><span className="m-act">Join</span><span className="m-act alt">Remind me at 9:55</span></div>
                  </div>
                </div>
              </article>

              {/* To-do: the bento's one peek */}
              <article className="tile t-mail" id="todo" aria-labelledby="todo-title">
                <span className="peeker" aria-hidden="true"><span className="head"><span className="eyes-look"><img loading="lazy" src="/assets/eyes-done.png" alt="" width="320" height="160" /></span></span></span>
                <div className="tile-text">
                  <h3 id="todo-title">One to-do list.</h3>
                  <p>Give a to-do a time and it reminds you. Saved in Apple Reminders.</p>
                </div>
                <div className="tile-demo">
                  <div className="todo" id="todo-list">
                    <button className="row" type="button" aria-pressed="false"><span className="box" aria-hidden="true"></span><span className="grow"><span className="t">Send the deck to Sam</span><span className="m">Today</span></span></button>
                    <button className="row timed" type="button" aria-pressed="false"><span className="box" aria-hidden="true"></span><span className="grow"><span className="t">Call the landlord</span><span className="m">15:00, reminds you</span></span></button>
                    <button className="row" type="button" aria-pressed="false"><span className="box" aria-hidden="true"></span><span className="grow"><span className="t">Buy oat milk</span><span className="m">Tomorrow</span></span></button>
                  </div>
                  <p className="sr-only" id="todo-count" aria-live="polite"></p>
                </div>
              </article>

              {/* Pocket */}
              <article className="tile t-clip" id="pocket" aria-labelledby="pocket-title">
                <div className="tile-text">
                  <h3 id="pocket-title">Pocket.</h3>
                  <p>Press <kbd>⌃⌥V</kbd> for your last 50 copies and the files you dropped on the notch. Passwords are never kept.</p>
                </div>
                <div className="tile-demo" id="clip-mock">
                  <ul className="clip-list" id="clip-list">
                    <li className="row" draggable="true"><span className="icon"><svg aria-hidden="true"><use href="#i-link" /></svg></span><span className="grow"><span className="t">meet.google.com/abc-defg-hij</span><span className="m">Link from Calendar</span></span></li>
                    <li className="row" draggable="true"><span className="icon"><svg aria-hidden="true"><use href="#i-file" /></svg></span><span className="grow"><span className="t">Deck_v3.pdf</span><span className="m">Dropped on the notch</span></span></li>
                    <li className="row" draggable="true"><span className="icon"><svg aria-hidden="true"><use href="#i-doc" /></svg></span><span className="grow"><span className="t">Invoice #2041, €240.00</span><span className="m">Text from Mail</span></span></li>
                  </ul>
                </div>
              </article>

              {/* Notes */}
              <article className="tile t-search" id="notes" aria-labelledby="notes-title">
                <div className="tile-text">
                  <h3 id="notes-title">Notes that stay safe.</h3>
                  <p>Write in the notch and it's saved in Apple Notes, in a Blink folder. They're on your iPhone too.</p>
                </div>
                <div className="tile-demo palette">
                  <div className="notes-app" aria-hidden="true">
                    <span className="folder-name">Blink</span>
                    <div className="row hit on"><span className="icon"><svg><use href="#i-note" /></svg></span><span className="grow t">Design review: questions</span><span className="kind">09:12</span></div>
                    <div className="row hit"><span className="icon"><svg><use href="#i-note" /></svg></span><span className="grow t">Gift ideas for Mum</span><span className="kind">Yesterday</span></div>
                    <div className="row hit"><span className="icon"><svg><use href="#i-note" /></svg></span><span className="grow t">Trip to Lisbon</span><span className="kind">Monday</span></div>
                  </div>
                </div>
              </article>

              {/* Dictation: dark */}
              <article className="tile dark t-af" id="dictate" aria-labelledby="dictate-title">
                <div className="tile-text">
                  <h3 id="dictate-title">Say it, Blink types it.</h3>
                  <p>Press <kbd>⌃⌥D</kbd> in any app and talk, in English, Hindi or both.</p>
                </div>
                <div className="tile-demo approve">
                  <div className="draft" id="dictate-text" aria-live="polite"><span className="to">Message to Sam</span><span className="typed"></span><span className="caret" aria-hidden="true"></span></div>
                  <div className="touch" id="mic">
                    <button type="button" id="mic-btn" aria-describedby="mic-label">
                      <span className="sr-only">Dictate (demo)</span>
                      <svg viewBox="-50 -50 100 100" aria-hidden="true">
                        <circle className="ring-bg" r="44" fill="none" strokeWidth="4" />
                        <circle className="ring" r="44" fill="none" strokeWidth="4" pathLength="100" strokeLinecap="round" transform="rotate(-90)" />
                        <g className="print" fill="none" strokeWidth="4" strokeLinecap="round">
                          <rect x="-9" y="-24" width="18" height="30" rx="9" />
                          <path d="M-18 0 A18 18 0 0 0 18 0 M0 18 L0 26" />
                        </g>
                        <path className="tick" d="M-18 2 L-5 15 L20 -12" fill="none" strokeWidth="6" strokeLinecap="round" strokeLinejoin="round" />
                      </svg>
                    </button>
                    <div className="touch-label" id="mic-label" aria-live="polite">Click to dictate</div>
                  </div>
                </div>
              </article>

            </div>
          </div>
        </section>

        {/* Showcase (light): one feature at a time */}
        <section id="more" className="light" aria-labelledby="more-title">
          <div className="wrap">
            <div className="head">
              <h2 id="more-title">Then it looks after the rest.</h2>
              <p className="sub">Your day, your habits and what you pick for the notch, plus eyes that tell you what's going on. Pick one.</p>
            </div>

            <div className="showcase">
              <div className="tabs" role="tablist" aria-label="More of what Blink does" aria-orientation="vertical">
                <button className="tab" type="button" role="tab" id="tab-day" aria-controls="day" aria-selected="true">Your day<small>Meetings, reminders, a timer</small></button>
                <button className="tab" type="button" role="tab" id="tab-habits" aria-controls="habits-panel" aria-selected="false" tabIndex="-1">Habits<small>A week at a glance</small></button>
                <button className="tab" type="button" role="tab" id="tab-widgets" aria-controls="widgets" aria-selected="false" tabIndex="-1">Widgets<small>Pick what the notch shows</small></button>
                <button className="tab" type="button" role="tab" id="tab-moods" aria-controls="moods" aria-selected="false" tabIndex="-1">Moods<small>What the eyes mean</small></button>
              </div>

              <div className="stage">
                <div className="panel" role="tabpanel" id="day" aria-labelledby="tab-day" tabIndex="0">
                  <div className="panel-text">
                    <h3>Knows what's next.</h3>
                    <p>Your Apple and Google calendars in one day. A card ten minutes before each meeting with a Join button, a nudge for every reminder, and a timer when you need to focus. Type <code>meet</code> to book a Google Meet call.</p>
                  </div>
                  <div className="panel-demo" id="day-mock">
                    <div className="peeks" aria-hidden="true">
                      <div className="mini-notch" style={{ '--c': 'var(--mint)' }}><img loading="lazy" src="/assets/eyes-headsup.png" alt="" width="52" height="26" />Design review in 10 min</div>
                      <div className="mini-notch" style={{ '--c': 'var(--orange)' }}><img src="/assets/eyes-idle.png" alt="" width="52" height="26" />Call the landlord</div>
                    </div>
                    <div className="timeline" role="img" aria-label="Timeline: standup 9:30, focus timer 10 to 12, lunch 12:30, design review 2 to 4 pm, gym 5:30 to 6:30.">
                      <div className="block short" style={{ '--c': 'var(--mint)', left: '5%', width: '5%' }}>Standup</div>
                      <div className="block" style={{ '--c': 'var(--blue-fill)', left: '10%', width: '20%' }}>Focus timer</div>
                      <div className="block" style={{ '--c': 'var(--orange)', left: '35%', width: '7.5%' }}>Lunch</div>
                      <div className="block" style={{ '--c': 'var(--yellow)', left: '50%', width: '20%' }}>Design review</div>
                      <div className="block" style={{ '--c': 'var(--green)', left: '85%', width: '10%' }}>Gym</div>
                      <div className="now" style={{ left: '3.3%' }}></div>
                    </div>
                    <div className="hours" aria-hidden="true"><span>9</span><span>11</span><span>13</span><span>15</span><span>17</span><span>19</span></div>
                  </div>
                </div>

                <div className="panel" role="tabpanel" id="habits-panel" aria-labelledby="tab-habits" tabIndex="0">
                  <div className="panel-text">
                    <h3>Habits, one box a day.</h3>
                    <p>Click a box to keep the day. Skip a day and nothing breaks, no guilt. Click today's boxes to try it.</p>
                  </div>
                  <div className="panel-demo" id="habits"></div>
                </div>

                <div className="panel" role="tabpanel" id="widgets" aria-labelledby="tab-widgets" tabIndex="0">
                  <div className="panel-text">
                    <h3>Your notch, your widgets.</h3>
                    <p>Pick what Today shows and put it in your order: the next meeting, what's playing, the next to-do, a reminder, your Mac's battery and memory.</p>
                  </div>
                  <div className="panel-demo" id="widgets-mock">
                    <div className="widgets" aria-hidden="true">
                      <div className="widget wide"><span className="w-kind">Next up · in 25 min</span><span className="w-big">Design review</span><span className="w-act">Join</span></div>
                      <div className="widget"><span className="w-kind">Playing</span><span className="w-big">Nothing playing</span><span className="w-small">Music and Spotify show up here</span></div>
                      <div className="widget"><span className="w-kind">Remind · in 40 min</span><span className="w-big">Call the landlord</span><span className="w-small">15:00</span></div>
                      <div className="widget wide mac"><span className="gauge" style={{ '--v': '82%', '--c': 'var(--green)' }}><b>82%</b>Battery</span><span className="gauge" style={{ '--v': '61%', '--c': 'var(--blue-fill)' }}><b>61%</b>Memory</span><span className="gauge" style={{ '--v': '18%', '--c': 'var(--orange)' }}><b>18%</b>CPU</span></div>
                    </div>
                  </div>
                </div>

                <div className="panel" role="tabpanel" id="moods" aria-labelledby="tab-moods" tabIndex="0">
                  <div className="panel-text">
                    <h3>One glance tells you.</h3>
                    <p>Blink's eyes change colour with what's going on. Mint when a meeting is close, green when something is done. Try the others, then make the eyes your own in Settings.</p>
                  </div>
                  <div className="panel-demo peek-stage">
                    <div className="peek" id="peek" aria-live="polite">
                      <div className="eyes-slot"><div className="eyes-look"><img id="peek-eyes" src="/assets/eyes-idle.png" alt="" width="320" height="160" /></div></div>
                      <span className="peek-text" id="peek-text">All clear</span>
                    </div>
                    <div className="moods" role="group" aria-label="Blink's moods">
                      <button className="mood" type="button" style={{ '--c': 'var(--rest)' }} data-mood="idle" data-text="All clear" aria-pressed="true"><i></i>At rest</button>
                      <button className="mood" type="button" style={{ '--c': 'var(--red)' }} data-mood="important" data-text="Call the landlord: it's 15:00" aria-pressed="false"><i></i>Needs you</button>
                      <button className="mood" type="button" style={{ '--c': 'var(--mint)' }} data-mood="headsup" data-text="Design review in 10 min" aria-pressed="false"><i></i>Time</button>
                      <button className="mood" type="button" style={{ '--c': 'var(--green)' }} data-mood="done" data-text="Reminder set for Friday" aria-pressed="false"><i></i>Done</button>
                    </div>
                  </div>
                </div>
              </div>
            </div>
          </div>
        </section>

        {/* Privacy (dark) */}
        <section id="privacy" className="band dark" aria-labelledby="privacy-title">
          <div className="wrap">
            <div className="head">
              <h2 id="privacy-title">Your Mac. Your apps.</h2>
              <p className="sub">Blink keeps your things in Apple's own apps, synced by your iCloud. There's no Blink server holding your day.</p>
            </div>

            {/* Where your data goes, drawn: Mac ↔ Apple's apps (iCloud) ↔ the services you connect, with your keys. */}
            <div className="vault" id="diagram" role="img" aria-label="Blink runs on your Mac. Your to-dos, notes and calendar are saved in Apple Reminders, Notes and Calendar and synced by your iCloud. Groq and Google are called straight from your Mac with your own key or sign-in. Pexilim stores none of it.">
              <div className="yours"><span>Yours</span></div>
              <div className="v-node">
                <div className="mini-mac"><div className="mm-screen"><i></i></div><div className="mm-base"></div></div>
                <b>Your Mac</b><span>Blink, Pocket and habits live here</span>
              </div>
              <div className="wire"><i></i><i></i></div>
              <div className="v-node">
                <div className="providers">
                  <span>Reminders</span><span>Notes</span><span>Calendar</span>
                </div>
                <b>Your Apple apps</b><span>Synced by your iCloud</span>
              </div>
              <div className="wire"><i></i><i></i></div>
              <div className="v-node">
                <div className="providers">
                  <span className="mail"><svg><use href="#i-key" /></svg>Groq</span><span>Google Calendar</span>
                </div>
                <b>Only if you connect them</b><span>Called straight from your Mac</span>
              </div>
            </div>
            <p className="pex"><span className="pex-chip">Pexilim</span>Not in the picture. Your sign-in only holds your email, so we know who uses Blink.</p>

            <ul className="facts">
              <li><svg aria-hidden="true"><use href="#i-mac" /></svg>Pocket never leaves your Mac</li>
              <li><svg aria-hidden="true"><use href="#i-lock" /></svg>Keys kept in your Mac's Keychain</li>
              <li><svg aria-hidden="true"><use href="#i-off" /></svg>No ads, no tracking in the app</li>
            </ul>
          </div>
        </section>

        {/* Setup (light) */}
        <section id="setup" className="light" aria-labelledby="setup-title">
          <div className="wrap">
            <div className="head">
              <h2 id="setup-title">Set up in two minutes.</h2>
              <p className="sub">Open it, sign in, allow your calendar. That's it.</p>
            </div>
            <div className="flow" id="flow">
              <span className="rail" aria-hidden="true"><i></i></span>
              <ol className="steps">
                <li className="step">
                  <div className="step-art art-dmg" aria-hidden="true">
                    <div className="dmg">
                      <span className="app"><img loading="lazy" src="/assets/apple-touch-icon.png" alt="" width="180" height="180" />Blink</span>
                      <svg className="drag" viewBox="0 0 48 16"><path d="M2 8h40M36 2l6 6-6 6" /></svg>
                      <span className="app"><span className="folder"></span>Applications</span>
                    </div>
                  </div>
                  <b>Download and open Blink.</b>
                  <span>The download starts as soon as you get early access. Drag Blink to Applications and open it.</span>
                </li>
                <li className="step">
                  <div className="step-art art-server" aria-hidden="true">
                    <span className="sb-btn">Sign in with Apple</span>
                    <ul className="progress">
                      <li className="ok">Free, every feature</li>
                      <li className="ok">No card needed</li>
                      <li className="ok">Nothing else is stored</li>
                    </ul>
                  </div>
                  <b>Sign in with Apple.</b>
                  <span>So we know who uses Blink and can tell you what changes. Your email can stay hidden.</span>
                </li>
                <li className="step">
                  <div className="step-art art-notch" aria-hidden="true">
                    <div className="mini-notch" style={{ '--c': 'var(--mint)' }}><img loading="lazy" src="/assets/eyes-headsup.png" alt="" width="52" height="26" />Design review in 10 min</div>
                    <div className="perm"><span>Calendar and Reminders</span><span className="on">Allowed</span></div>
                    <div className="perm"><span>Groq key, optional</span><span className="dots">••••••••</span></div>
                  </div>
                  <b>Allow your calendar.</b>
                  <span>Your next meeting shows up in the notch. Add a free Groq key for Ask and better dictation.</span>
                </li>
              </ol>
            </div>
          </div>
        </section>

        {/* FAQ (mist) */}
        <section id="faq" className="mist" aria-labelledby="faq-title">
          <div className="wrap faq-grid">
            <div className="head"><h2 id="faq-title">Questions.</h2><p className="sub">Something missing? Write to <a href="mailto:hello@blinkk.app">hello@blinkk.app</a>.</p></div>
            <div className="faq">
              <details><summary>When can I get it?</summary><p>Blink is opening to the first 100 people. <a href="#waitlist">Get early access</a>, and once those spots are taken, join the waitlist and we'll email you when we let more people in.</p></details>
              <details><summary>What does it cost?</summary><p>Nothing. Blink is free during early access, every feature, with no card. If that ever changes, we'll tell you by email well before, and what you use today stays free. If you enjoy it, you can <a href="https://buymeacoffee.com/uxabhi" rel="noopener">buy me a coffee</a>.</p></details>
              <details><summary>Which Macs does it run on?</summary><p>MacBooks with a notch, running macOS 26 or later.</p></details>
              <details><summary>What if I lose my Mac?</summary><p>Your to-dos are in Apple Reminders, your notes in Apple Notes and your meetings in your calendars, so iCloud and Google keep them. Sign in on a new Mac and they're back in the notch. Habits and Pocket stay on the Mac they were made on.</p></details>
              <details><summary>Is my data safe?</summary><p>Blink has no server for your things. To-dos, notes and calendar stay in Apple's own apps and your iCloud. Questions you ask and dictation go straight from your Mac to Groq with your own key, or stay on your Mac with Apple's model. Your sign-in holds only your email. See the <a href="/privacy">privacy policy</a> for the details.</p></details>
              <details><summary>Do I need an AI key?</summary><p>No. Without one, Blink uses Apple's model on your Mac. A free Groq key makes answers faster and dictation much better at Hindi, Hinglish and accents. Setup shows you how to get one in a minute.</p></details>
              <details><summary>Does Blink use my Google account?</summary><p>Only if you connect it, in Settings › Calendar. Blink then shows your Google Calendar events in the notch and can book a Google Meet call when you ask, so Google emails the invites. The sign-in stays in your Mac's Keychain. Blink doesn't read your mail or files, never sells or shares Google data, and never uses it for ads or to train AI. Details are in the <a href="/privacy#google">privacy policy</a>.</p></details>
              <details><summary>Is there an iPhone app?</summary><p>Not yet. Your to-dos and notes already reach your iPhone through Apple Reminders and Notes.</p></details>
            </div>
          </div>
        </section>

        {/* Waitlist (dark) */}
        <section id="waitlist" className="band dark end" aria-labelledby="waitlist-title">
          <div className="wrap">
            <div className="end-eyes eyes-look" aria-hidden="true"><img src="/assets/eyes-idle.png" alt="" width="320" height="160" /></div>
            <h2 id="waitlist-title">Get early access.</h2>
            {/* waitlist.js swaps these when the 100 spots are gone (or keeps the early copy if the count can't load). */}
            <p className="sub" id="wl-sub" data-full="All 100 early spots are taken. Join the waitlist and we'll write as soon as we let more people in.">Blink opens to the first 100 people. Try it on your Mac and tell us what you think.</p>
            <p className="wl-spots" id="wl-spots" aria-live="polite"></p>

            <form className="waitlist" id="waitlist-form" noValidate>
              <div className="wl-row">
                <label className="wl-label" htmlFor="wl-email">Email</label>
                <input className="wl-input" id="wl-email" name="email" type="email" inputMode="email" autoComplete="email" required maxLength="254" placeholder="you@example.com" aria-describedby="wl-status" />
              </div>
              <div className="hp" aria-hidden="true">
                <label htmlFor="wl-website">Website</label>
                <input id="wl-website" name="website" type="text" tabIndex="-1" autoComplete="off" />
              </div>
              <div className="wl-consent">
                <input id="wl-consent" name="consent" type="checkbox" required aria-describedby="wl-status" />
                <label htmlFor="wl-consent">Email me about Blink: my download link or my spot on the waitlist. I can unsubscribe anytime.</label>
              </div>
              <div className="wl-consent" id="wl-feedback-row">
                <input id="wl-feedback" name="feedback" type="checkbox" aria-describedby="wl-status" />
                <label htmlFor="wl-feedback">I'll try Blink and share honest feedback, and you may ask me for a short review.</label>
              </div>
              <p className="wl-fine">We keep your email, when you joined and what you agreed to. Nothing else. <a href="/privacy#waitlist">How we handle it</a>.</p>
              <button className="btn wl-submit" type="submit" id="wl-submit">Get early access</button>
              <p className="wl-status" id="wl-status" role="status" aria-live="polite"></p>
              <noscript><p className="wl-status">This form needs JavaScript. To join, email <a href="mailto:hello@blinkk.app">hello@blinkk.app</a>.</p></noscript>
            </form>

            {/* After an early-access download starts (waitlist.js): a thank-you, never a gate. */}
            <dialog className="coffee" id="coffee-dialog" aria-labelledby="coffee-title">
              <img src="/assets/eyes-done.png" alt="" width="160" height="80" />
              <p className="coffee-title" id="coffee-title" role="heading" aria-level="2">Blink is on its way.</p>
              <p>It's free, built by one designer who loves to build. If you'd like to support the creator, a coffee keeps Blink going.</p>
              <div className="coffee-actions">
                <a className="btn" href="https://buymeacoffee.com/uxabhi" data-coffee>Buy me a coffee</a>
                <button className="btn ghost" type="button" id="coffee-close">Maybe later</button>
              </div>
              <p className="coffee-fine">Blink stays free either way.</p>
            </dialog>
          </div>
        </section>
      </main>

      <SiteFooter />

      <PageScripts srcs={["/js/config.js", "/js/vendor/gsap.min.js", "/js/vendor/ScrollTrigger.min.js", "/js/main.js", "module:/js/waitlist.js"]} />
    </>
  );
}
