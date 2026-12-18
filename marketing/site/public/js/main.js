// Blink site: the eyes, the hero notch and the small demos.
// Every demo works without GSAP; motion runs only when GSAP loaded and the visitor allows motion.
const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
const motion = !reduce && window.gsap && window.ScrollTrigger;
if (!motion) document.documentElement.classList.remove("intro-on"); // no GSAP: no welcome screen, the page as it is
const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => [...r.querySelectorAll(s)];
const POP = "cubic-bezier(.34, 1.56, .64, 1)";

/* ---------- Eyes: look toward the pointer, blink now and then ---------- */
if (!reduce) {
  let raf = 0, px = 0, py = 0;
  const aim = () => {
    raf = 0;
    for (const el of $$(".eyes-look")) {
      const r = el.getBoundingClientRect();
      if (r.bottom < 0 || r.top > innerHeight || !r.width) continue;
      const dx = px - (r.left + r.width / 2), dy = py - (r.top + r.height / 2);
      const d = Math.hypot(dx, dy) || 1, k = Math.min(1, d / 360);
      el.style.transform = `translate(${(dx / d) * k * r.width * 0.06}px, ${(dy / d) * k * r.height * 0.1}px)`;
    }
  };
  addEventListener("pointermove", (e) => {
    px = e.clientX; py = e.clientY;
    if (!raf) raf = requestAnimationFrame(aim);
  }, { passive: true });

  const blink = () => {
    if (!document.hidden) {
      for (const img of $$(".eyes-look img:not(.css-blink)")) { // the footer's eyes blink in CSS
        img.animate([{ transform: "scaleY(1)" }, { transform: "scaleY(.08)" }, { transform: "scaleY(1)" }],
          { duration: 170, easing: "cubic-bezier(.4, 0, .2, 1)" });
      }
    }
    setTimeout(blink, 2600 + Math.random() * 3600);
  };
  setTimeout(blink, 1600);
}

/* ---------- Film: click to play, with sound; the browser's controls pause it ---------- */
const video = $("#film-video"), playBtn = $("#film-play");
const playLabel = playBtn.querySelector("span:last-child");
const playFilm = () => {
  playBtn.hidden = true;
  video.controls = true;
  video.play().catch(() => {}); // the visitor can still press play in the controls
};
playBtn.addEventListener("click", playFilm);
$("[data-play-film]").addEventListener("click", playFilm);
// At the end: back to the poster with "Play again".
video.addEventListener("ended", () => {
  video.controls = false;
  video.currentTime = 0;
  playLabel.textContent = "Play again";
  playBtn.hidden = false;
});
// Scrolled away while playing: pause (the controls resume it); sound shouldn't follow you down the page.
new IntersectionObserver(([entry]) => {
  if (!entry.isIntersecting && !video.paused) video.pause();
}, { threshold: 0.25 }).observe(video);


/* ---------- Moods ---------- */
const moods = $$(".mood");
for (const m of moods) new Image().src = `assets/eyes-${m.dataset.mood}.png`; // no flash on switch
for (const b of moods) {
  b.addEventListener("click", () => {
    for (const o of moods) o.setAttribute("aria-pressed", String(o === b));
    const idle = b.dataset.mood === "idle";
    const colour = getComputedStyle(b).getPropertyValue("--c").trim();
    const img = $("#peek-eyes");
    img.src = `assets/eyes-${b.dataset.mood}.png`;
    $("#peek-text").textContent = b.dataset.text;
    $("#peek-text").style.color = idle ? "" : colour;
    $("#peek").style.setProperty("--mood-glow", idle ? "" : colour);
    if (!reduce) img.animate([{ transform: "scale(.85)" }, { transform: "scale(1)" }], { duration: 420, easing: POP });
  });
}

/* ---------- Ask: model picker ---------- */
const models = $$(".model");
for (const b of models) {
  b.addEventListener("click", () => {
    for (const o of models) o.setAttribute("aria-pressed", String(o === b));
    $("#model-note").textContent = b.dataset.note;
  });
}

/* ---------- To-do: click to tick one off ---------- */
const todo = $("#todo-list");
for (const row of $$(".row", todo)) {
  row.addEventListener("click", () => {
    const done = row.getAttribute("aria-pressed") !== "true";
    row.setAttribute("aria-pressed", String(done));
    $("#todo-count").textContent = done ? `${$(".t", row).textContent}, done.` : `${$(".t", row).textContent}, open again.`;
  });
}

/* ---------- Pocket: drag a copy out ---------- */
for (const li of $$("#clip-list li")) {
  li.addEventListener("dragstart", (e) => e.dataTransfer.setData("text/plain", $(".t", li).textContent));
}

/* ---------- Habits: a week of boxes, like the app; a kept day is a filled box ---------- */
// 1 kept, 0 open, -1 skipped (skips never break anything, §36.2). Today is Thursday; later days can't be ticked yet.
const DAYS = ["M", "T", "W", "T", "F", "S", "S"], TODAY = 3;
const HABITS = [
  { name: "Read 20 minutes", c: "var(--orange)", week: [1, 1, 0, 0] },
  { name: "Drink water", c: "var(--blue-fill)", week: [1, 1, 1, 1] },
  { name: "Gym", c: "var(--green)", week: [1, -1, 1, 0] },
];
const habitsEl = $("#habits");
const renderHabits = () => {
  habitsEl.innerHTML = `<div class="hweek"><span></span>${DAYS.map((d, i) => `<span class="hday${i === TODAY ? " today" : ""}">${d}</span>`).join("")}</div>`
    + HABITS.map((h, i) => `<div class="hrow" style="--c:${h.c}"><span class="hname"><i aria-hidden="true">${h.name[0]}</i>${h.name}</span>${DAYS.map((d, j) => {
      const v = h.week[j];
      if (j === TODAY) return `<button type="button" class="hbox${v === 1 ? " on" : ""}" data-i="${i}" aria-pressed="${v === 1}" aria-label="${h.name}, today"></button>`;
      return `<span class="hbox${v === 1 ? " on" : v === -1 ? " skipped" : j > TODAY ? " later" : ""}"></span>`;
    }).join("")}</div>`).join("");
};
renderHabits();
habitsEl.addEventListener("click", (e) => {
  const btn = e.target.closest("button[data-i]");
  if (!btn) return;
  const h = HABITS[btn.dataset.i];
  h.week[TODAY] = h.week[TODAY] === 1 ? 0 : 1;
  renderHabits();
  const again = $(`button[data-i="${btn.dataset.i}"]`);
  again.focus();
  if (h.week[TODAY] === 1 && !reduce) again.animate([{ transform: "scale(.6)" }, { transform: "scale(1.15)" }, { transform: "scale(1)" }], { duration: 420, easing: POP });
});

/* ---------- Showcase: one feature at a time (ARIA tabs, arrow keys move and select) ---------- */
const tabs = $$('[role="tab"]');
const intros = {}; // panel id → its demo's entrance; each runs once, the first time the panel shows
const select = (tab, focus) => {
  for (const t of tabs) {
    const on = t === tab;
    t.setAttribute("aria-selected", String(on));
    t.tabIndex = on ? 0 : -1;
    $("#" + t.getAttribute("aria-controls")).hidden = !on;
  }
  if (focus) tab.focus();
  tab.scrollIntoView({ block: "nearest", inline: "nearest" }); // keeps the picked pill in view on phones
  const id = tab.getAttribute("aria-controls");
  intros[id]?.();
  delete intros[id];
};
for (const t of tabs) t.addEventListener("click", () => select(t));
$(".tabs").addEventListener("keydown", (e) => {
  const i = tabs.indexOf(document.activeElement);
  const step = { ArrowDown: 1, ArrowRight: 1, ArrowUp: -1, ArrowLeft: -1 }[e.key];
  const next = e.key === "Home" ? 0 : e.key === "End" ? tabs.length - 1 : step ? (i + step + tabs.length) % tabs.length : -1;
  if (i < 0 || next < 0) return;
  e.preventDefault();
  select(tabs[next], true);
});
// Without JS every panel shows, one under the other; with it they share one stage.
$(".showcase").dataset.ready = "";
for (const t of tabs.slice(1)) $("#" + t.getAttribute("aria-controls")).hidden = true;

/* ---------- Dictation: click, "talk", and the words arrive already tidied ---------- */
const mic = $("#mic"), micBtn = $("#mic-btn"), micLabel = $("#mic-label"), typed = $("#dictate-text .typed");
const SAID = "Haan, kal ki meeting ke baad main deck bhej dunga. Let's finalise the plan, theek hai?";
let micTimer = 0;
micBtn.addEventListener("click", () => {
  if (mic.classList.contains("busy")) return;
  clearTimeout(micTimer);
  if (mic.classList.contains("done")) {
    mic.classList.remove("done"); micLabel.classList.remove("ok");
    typed.textContent = ""; micLabel.textContent = "Click to dictate";
    return;
  }
  mic.classList.add("busy");
  micLabel.textContent = "Listening…";
  const finish = () => { mic.classList.replace("busy", "done"); micLabel.classList.add("ok"); micLabel.textContent = "Typed where your cursor was."; typed.textContent = SAID; };
  if (reduce) return finish();
  let n = 0;
  const step = () => {
    typed.textContent = SAID.slice(0, (n += 3));
    if (n < SAID.length) micTimer = setTimeout(step, 40); else finish();
  };
  micTimer = setTimeout(step, 700);
});

/* ---------- Hero: the notch shows one moment of the day after another; the buttons under the Mac pick one ---------- */
// Mood colours from tokens.json. Example people and places only, nothing personal.
const MOMENTS = [
  { tab: "Calendar", mood: "var(--blue-fill)", kind: "Next up", when: "in 10 min", q: "Design review with Sam",
    a: "Google Meet, with Sam and Priya. Your notes from last week are in Notes.", acts: ["Join", "Later"] },
  { tab: "To-do", mood: "var(--red)", kind: "Remind", when: "15:00", q: "Call the landlord",
    a: "You added this on Monday. It's in Reminders, so your iPhone has it too.", acts: ["Done", "In 1 hour"] },
  { tab: "Music", mood: "var(--mint)", kind: "Playing", when: "Spotify", q: "Nothing playing",
    a: "Press play in Music or Spotify and the song shows here, with play and skip.", acts: ["Open Spotify", "Hide"] },
  { tab: "Habits", mood: "var(--green)", kind: "Habit", when: "Today", q: "Drink water: 4 days this week",
    a: "Click today's box to keep it. Missed a day? Nothing breaks.", acts: ["Done", "Not today"] },
  { tab: "Timer", mood: "var(--orange)", kind: "Timer", when: "25 min", q: "Focus until 10:45",
    a: "The eyes count down with you. Type “timer 20” in the bar to start another.", acts: ["Pause", "Stop"] },
];
const heroNotch = $("#hero-notch"), momentEl = $(".moment", heroNotch), momentBar = $("#hero-moments");
let momentAt = 0, picked = false;
const fillMoment = (m) => {
  heroNotch.style.setProperty("--mood", m.mood);
  $(".m-kind", momentEl).textContent = m.kind;
  $(".m-when", momentEl).textContent = m.when;
  $(".notch-q", momentEl).textContent = m.q;
  $(".notch-a", momentEl).textContent = m.a;
  $$(".m-act", momentEl).forEach((el, i) => (el.textContent = m.acts[i]));
};
const showMoment = (i) => {
  momentAt = i;
  $$(".moment-btn", momentBar).forEach((b, j) => b.setAttribute("aria-pressed", String(j === i)));
  if (!motion) return fillMoment(MOMENTS[i]);
  gsap.timeline()
    .to(momentEl, { autoAlpha: 0, y: -6, filter: "blur(4px)", duration: 0.18, ease: "power2.in", onComplete: () => fillMoment(MOMENTS[i]) })
    .fromTo(momentEl, { y: 8 }, { autoAlpha: 1, y: 0, filter: "blur(0px)", duration: 0.4, ease: "power3.out" })
    .fromTo($(".eyes-look img", heroNotch), { scaleY: 1 }, { scaleY: 0.08, duration: 0.08, yoyo: true, repeat: 1, ease: "power2.inOut" }, 0.05);
};
for (const [i, m] of MOMENTS.entries()) {
  const b = document.createElement("button");
  b.type = "button"; b.className = "moment-btn"; b.style.setProperty("--mood", m.mood);
  b.innerHTML = `<i aria-hidden="true"></i>${m.tab}`;
  b.setAttribute("aria-pressed", String(i === 0));
  // A pick stops the tour, so the visitor can read it.
  b.addEventListener("click", () => { picked = true; momentBar.classList.remove("auto"); momentEl.setAttribute("aria-live", "polite"); if (i !== momentAt) showMoment(i); });
  momentBar.append(b);
}
// The bar's CSS fill sets the pace (paused on hover and focus); when it is full, the next moment comes.
momentBar.addEventListener("animationend", () => showMoment((momentAt + 1) % MOMENTS.length));
// Off screen, the tour waits (no repaints nobody sees).
new IntersectionObserver(([e]) => momentBar.classList.toggle("away", !e.isIntersecting)).observe($("#hero-mac"));
function startMoments() { if (!reduce && !picked) momentBar.classList.add("auto"); }
fillMoment(MOMENTS[0]);
if (!motion) startMoments();

/* ---------- Scroll motion (GSAP) ---------- */
if (motion) {
  gsap.registerPlugin(ScrollTrigger);
  const onEnter = (trigger, fn, start = "top 72%") => ScrollTrigger.create({ trigger, start, once: true, onEnter: fn });


  // Welcome → notch → page, scrubbed by the scroll while the hero holds still:
  // the black screen shrinks into the menu bar's notch and Blink's eyes fly in with it; then the hero comes up
  // under it, the Mac's notch opens and the highlights are drawn. Positions are measured, so any screen size lines up.
  const intro = $("#intro"), headNotch = $(".head-notch"), introEyes = $(".intro-eyes", intro);
  const header = $(".site-head");
  const box = (el) => el.getBoundingClientRect();
  gsap.set(".hero mark.hl", { "--hl": "0%" });
  const welcome = gsap.timeline({
    defaults: { ease: "none" },
    scrollTrigger: {
      trigger: ".hero", start: () => `top ${header.offsetHeight}px`, end: "+=150%", pin: true, scrub: 0.8,
      invalidateOnRefresh: true,
      onUpdate: (st) => { if (st.progress > 0.97) startMoments(); },
    },
  })
    // The words lift, blur and fade; the eyes stay, they are about to fly.
    .to(".intro-scroll", { autoAlpha: 0, duration: 0.1 }, 0)
    .to(".intro-hi-words", { autoAlpha: 0, y: -24, filter: "blur(6px)", duration: 0.18 }, 0)
    .to(".intro-name, .intro-what", { autoAlpha: 0, y: -24, filter: "blur(6px)", duration: 0.18 }, 0.06)
    .to(intro, {
      "--ix": () => `${box(headNotch).left}px`,
      "--ib": () => `${innerHeight - box(headNotch).bottom}px`,
      "--ir": "16px", duration: 0.5, ease: "power2.inOut",
    }, 0.1)
    .to(introEyes, {
      x: () => { const a = box(introEyes), b = box($(".eyes-look", headNotch)); return b.left + b.width / 2 - (a.left + a.width / 2); },
      y: () => { const a = box(introEyes), b = box($(".eyes-look", headNotch)); return b.top + b.height / 2 - (a.top + a.height / 2); },
      scale: () => box($(".eyes-look", headNotch)).width / box(introEyes).width,
      duration: 0.5, ease: "power2.inOut",
    }, 0.1)
    .set(intro, { autoAlpha: 0 }, 0.6)
    .from(".hero-in", { y: 40, opacity: 0, filter: "blur(10px)", duration: 0.25, stagger: 0.04, ease: "power2.out" }, 0.5)
    .from("#hero-mac, #hero-moments", { y: 120, scale: 0.94, opacity: 0, duration: 0.35, ease: "power2.out" }, 0.6)
    .fromTo(".screen", { "--p": 0 }, { "--p": 1, duration: 0.15, ease: "power2.inOut" }, 0.82)
    .to(".hero mark.hl", { "--hl": "100%", duration: 0.12, stagger: 0.06, ease: "power1.inOut" }, 0.8);
  // Opacity, not autoAlpha, above: the hero stays in the accessibility tree. Keyboard users don't scroll, so the first
  // Tab skips the welcome (the overlay would hide the focus ring).
  addEventListener("focusin", () => { const st = welcome.scrollTrigger; if (st.progress < 1) scrollTo(0, st.end); }, { once: true });

  // Section titles arrive word by word, once. The words stay one text run for screen readers.
  for (const h of $$(".head h2, .end h2")) {
    h.innerHTML = h.textContent.trim().split(/\s+/).map((w) => `<span class="word">${w}</span>`).join(" ");
    gsap.from($$(".word", h), { opacity: 0, yPercent: 40, filter: "blur(6px)", duration: 0.7, stagger: 0.05, ease: "power3.out",
      clearProps: "all", scrollTrigger: { trigger: h, start: "top 85%", once: true } });
  }

  // Bento: the tiles that enter together rise and unblur together, a short stagger apart.
  // Opacity, not autoAlpha, so demos not yet revealed stay reachable by Tab.
  gsap.set(".tile", { opacity: 0, y: 28, filter: "blur(8px)" });
  ScrollTrigger.batch(".tile", {
    start: "top 90%", once: true,
    onEnter: (tiles) => gsap.to(tiles, { opacity: 1, y: 0, filter: "blur(0px)", duration: 0.8, stagger: 0.08, ease: "power3.out", clearProps: "transform,filter" }),
  });

  // Ask: the answer arrives a beat after the tile.
  const answer = $("#ask-mock .bubble-a");
  gsap.set(answer, { autoAlpha: 0, y: 6 });
  onEnter("#ask-mock", () => gsap.to(answer, { autoAlpha: 1, y: 0, duration: 0.5, delay: 0.8, ease: "power3.out" }));

  // Showcase demos play once, when their panel first shows (Day when the section scrolls in).
  const dayIn = () => gsap.from("#day-mock .block", { scaleX: 0, duration: 0.7, delay: 0.15, stagger: 0.08, ease: "power3.out" });
  onEnter(".showcase", () => { if (intros.day) { delete intros.day; dayIn(); } });
  intros.day = dayIn;
  // The film grows to full size as it comes up.
  gsap.fromTo(".film-frame", { scale: 0.9 }, { scale: 1, ease: "none", scrollTrigger: { trigger: ".film-frame", start: "top bottom", end: "top 30%", scrub: 0.6 } });
  intros.widgets = () => gsap.from("#widgets-mock .widget", { y: 16, opacity: 0, duration: 0.5, delay: 0.15, stagger: 0.07, ease: "power3.out", clearProps: "transform,opacity" });

  // Privacy: the Mac, the server and the AI come up in order, then the wires draw between them.
  gsap.timeline({ scrollTrigger: { trigger: "#diagram", start: "top 75%", once: true } })
    .from("#diagram .v-node", { y: 24, opacity: 0, duration: 0.6, stagger: 0.18, ease: "power3.out" })
    .from("#diagram .wire", matchMedia("(max-width: 820px)").matches   // the wires run down on phones
      ? { scaleY: 0, transformOrigin: "top", duration: 0.5, stagger: 0.2, ease: "power2.out" }
      : { scaleX: 0, transformOrigin: "left", duration: 0.5, stagger: 0.2, ease: "power2.out" }, 0.3)
    .from("#diagram .key", { scale: 0, rotate: -90, duration: 0.5, ease: "back.out(2)" }, 0.7);

  // Setup: the rail draws as you read down it; each step's card rises as the rail gets there.
  const mm = gsap.matchMedia();
  mm.add({ wide: "(min-width: 821px)", narrow: "(max-width: 820px)" }, ({ conditions: c }) => {
    gsap.fromTo("#flow .rail i", c.wide ? { scaleX: 0, scaleY: 1 } : { scaleY: 0, scaleX: 1 }, { scaleX: 1, scaleY: 1, ease: "none",
      scrollTrigger: { trigger: "#flow", start: c.wide ? "top 80%" : "top 70%", end: c.wide ? "top 30%" : "bottom 70%", scrub: 0.5 } });
  });
  gsap.set(".step", { opacity: 0, y: 28, filter: "blur(8px)" });
  ScrollTrigger.batch(".step", {
    start: "top 85%", once: true,
    onEnter: (steps) => gsap.to(steps, { opacity: 1, y: 0, filter: "blur(0px)", duration: 0.8, stagger: 0.15, ease: "power3.out", clearProps: "transform,filter" }),
  });
  // Sign-in ticks through its promises, and the meeting drops into the notch.
  gsap.from(".art-server .progress li", { opacity: 0, x: -8, duration: 0.4, stagger: 0.25, delay: 0.5, ease: "power2.out",
    scrollTrigger: { trigger: ".art-server", start: "top 80%", once: true } });
  gsap.from(".art-notch .mini-notch", { yPercent: -100, duration: 0.6, delay: 0.6, ease: "power3.out",
    scrollTrigger: { trigger: ".art-notch", start: "top 80%", once: true } });

  // Footer: the name rises into the screen's bottom edge as the page ends.
  gsap.fromTo(".wordmark", { yPercent: 45 }, { yPercent: 0, ease: "none", scrollTrigger: { trigger: ".site-foot", start: "top bottom", end: "bottom bottom", scrub: 0.6 } });

  // The header notch's eyes glance the way you scroll, then settle.
  const glancers = $$(".head-notch img");
  let settle = 0;
  ScrollTrigger.create({ start: 0, end: "max", onUpdate: (st) => {
    for (const img of glancers) img.style.translate = `0 ${st.direction * 9}%`;
    clearTimeout(settle);
    settle = setTimeout(() => { for (const img of glancers) img.style.translate = ""; }, 260);
  } });

  // The pin adds space above the content after the browser jumped to #waitlist etc.; jump again once laid out.
  document.fonts?.ready.then(() => { ScrollTrigger.refresh(); if (location.hash) document.getElementById(decodeURIComponent(location.hash.slice(1)))?.scrollIntoView(); });
}
