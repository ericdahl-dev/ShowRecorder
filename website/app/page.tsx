import type { CSSProperties, ReactNode } from "react";
import { AppStoreBadge } from "@/components/AppStoreBadge";
import { BetaLink } from "@/components/BetaLink";
import { GetBand } from "@/components/GetBand";
import { Arrow } from "@/components/Header";
import { PriceText } from "@/components/PriceText";
import { Screenshot } from "@/components/Screenshot";
import { ShowWindow } from "@/components/ShowWindow";
import { SignupForm } from "@/components/SignupForm";
import { SitePage } from "@/components/SitePage";
import { newestRelease } from "@/lib/changelog";
import { PAGES, pageMetadata } from "@/lib/metadata";
import { SHOTS } from "@/lib/screenshots";
import { PRO_PRICE_TEXT, ctaNote, soundcheckPlayerLink } from "@/lib/site";
import { faqPageJsonLd, jsonLdScript, softwareApplicationJsonLd, webSiteJsonLd } from "@/lib/structuredData";

export const metadata = pageMetadata(PAGES.home);

// Copy: scratchpad ia.md (#350), with the site-wide corrections: "iPhone and iPad", lowercase
// "mixer" in prose, "Coming soon to the App Store", Mac named once (in the FAQ).

// The phone screenshots sit in panels at most 300 px wide; the iPad and the Mac in frames up to 628 px.
const PHONE_SIZES = "(min-width: 1024px) 300px, 60vw";
const WIDE_SIZES = "(min-width: 1024px) 628px, 100vw";

// What you need: one short line each, so the list and the Mac beside it fit one screen.
const needs = [
  {
    title: "A class-compliant USB mixer",
    body: "Or a USB audio interface. The XR18, MR18, X32 and M32 also send their channel names.",
  },
  {
    title: "An iPhone or iPad",
    body: "A USB-C iPhone (iPhone 15 or later) or an iPad, on iOS 26 or iPadOS 26.",
  },
  {
    title: "A cable or a powered hub",
    body: "A powered USB-C hub charges the iPhone while the mixer and a drive are plugged in.",
  },
  {
    title: "Storage",
    body: "About 9.3 GB per hour for 18 channels at 48 kHz. A USB drive for a second Copy is optional.",
  },
  {
    title: "Wi-Fi (optional)",
    body: "The mixer's own network, for channel names and colors. No internet is needed.",
  },
  {
    title: "Or a Mac, in the beta",
    body: "ShowRecorder for Mac is in the public TestFlight beta, on macOS 26.",
  },
];

// Three steps, each with the screen it ends on.
const steps = [
  {
    title: "Plug in and link the mixer",
    body: "Connect the mixer's USB. On its Wi-Fi, Find Mixers reads the channel names and colors.",
    shot: SHOTS.mixerLink,
  },
  {
    title: "Press record",
    body: "The Take starts with the Pre-roll from before your press. Tap the flag to add a Marker.",
    shot: SHOTS.heroPhone,
  },
  {
    title: "Open the files",
    body: "One WAV file per channel, in the Show's folder in the Files app, named from the mixer.",
    shot: SHOTS.x32Files,
  },
];

// The features section: three with their screens, then the rest as plain rows. On a phone the last two rows are left
// out (card--more); the Features page has every one.
const shown = [
  {
    title: "Marks songs as you record",
    body: "Tap the flag at each song. Markers go into every Stem and the Reaper project.",
    shot: SHOTS.markers,
  },
  {
    title: "Hands your DAW a project",
    body: "With Pro, each Show gets a report of its Takes, levels and Gaps, and a Reaper project.",
    shot: SHOTS.show,
  },
  {
    title: "Reads on a bright stage",
    body: "Big meters with a target band, clip marks, and a Sunlight appearance for daylight.",
    shot: SHOTS.sunlight,
  },
];

const rows = [
  {
    title: "A second copy as you record",
    body: "With Pro, every Take is written to the Device and a USB drive at once. If the Drive drops out, the Gap is filled in after the Take.",
  },
  {
    title: "Nothing lost to a crash",
    body: "Files are saved every 2 seconds. If the app is closed mid-Take, it finishes that Take the next time it opens.",
  },
  {
    title: "Apple Watch remote",
    body: "See the Take's time, drop Markers, and start or stop a Take from your wrist.",
  },
  {
    title: "Templates for each venue",
    body: "Save a room's channel names, mixer, Show name and Pre-roll, and start a Show from it in one tap.",
    more: true,
  },
  {
    title: "Dropouts marked, files in sync",
    body: "A phone call leaves silence of the exact length with a Marker, so every file stays in step with your video.",
    more: true,
  },
];

const plans = [
  {
    title: "Free",
    price: "$0",
    items: [
      "Records every USB Channel, on your iPhone or iPad",
      "Generic names on the files, such as USB 07",
      "Pre-roll, and up to 3 Markers per Take",
      "Crash recovery and the Apple Watch remote",
      "Every past Show stays open",
    ],
  },
  {
    title: "14-day Trial",
    price: "$0 for 14 days",
    items: [
      "Everything in Pro, at no cost",
      "Start it once, at first launch or in Settings",
      "When it ends, the app goes back to Free; a Take in progress is never stopped",
    ],
  },
  {
    title: "Pro",
    price: `${PRO_PRICE_TEXT}, once`,
    items: [
      "Names and colors from the mixer, on the files",
      "Channel names you type, on the files",
      "A second Copy on a Drive, with Repair",
      "Unlimited Markers",
      "The Show report and Reaper project",
      "96 kHz recording",
      "Templates for each venue",
      "At a launch price, shared with Family Sharing and across your devices",
    ],
  },
];

// `a` is the plain answer (also used for the FAQ structured data); `node`, when set, is how it renders.
const faqs: { q: string; a: string; node?: ReactNode }[] = [
  {
    q: "Is ShowRecorder safe for a real gig?",
    a: "The recording works as described here: files are saved every 2 seconds, an app closed mid-Take finishes that Take the next time it opens, and a Take never stops because of a Trial or a limit. Record a test Take with your own mixer before the show, and keep a backup recording for a gig you can't repeat. A USB drive gives you a second Copy as you record.",
  },
  {
    q: "What does ShowRecorder cost?",
    a: `Nothing to download: Free records every USB Channel. Pro is a one-time purchase at a launch price of ${PRO_PRICE_TEXT}, and the 14-day Trial in Settings › Pro lets you try it first. The public beta on TestFlight is free to join too, and buying Pro in the beta isn't charged; TestFlight builds expire after 90 days, so install the newest build to carry on.`,
  },
  {
    q: "How much space does a Show take?",
    a: "About 9.3 GB per hour for 18 channels at 48 kHz, on each place it is written to. Fewer channels take less: 2 channels take about 1 GB per hour. The record screen shows the time left on the Device and the Drive.",
  },
  {
    q: "Do I need an internet connection?",
    a: "No. Recording needs only the USB cable. Joining the mixer's Wi-Fi adds channel names and colors, and that is a local network, not the internet. When there is a connection the app sends crash reports and usage, never your recordings or names, and Settings › Share crash reports and usage turns that off.",
  },
  {
    q: "Which mixers work?",
    a: "Any class-compliant USB mixer or audio interface records every channel it sends. Mixer Link adds channel names and colors for the Behringer X Air XR18 and MR18, which record 18 USB Channels; on other mixers you can type names with Pro. The Behringer X32 and Midas M32 work too: all 32 USB Channels, with names and colors from the mixer, run on real desks. Planned next: Pioneer DJM mixers. Others, such as the Behringer Wing and Allen & Heath Qu and SQ, are being looked at. The list is under Supported mixers on the Features page.",
    node: (
      <>
        Any class-compliant USB mixer or audio interface records every channel it sends. Mixer Link adds channel names
        and colors for the Behringer X Air <a href="/mixers/xr18">XR18 and MR18</a>, which record 18 USB Channels; on
        other mixers you can type names with Pro. The Behringer <a href="/mixers/x32">X32 and Midas M32</a> work too:
        all 32 USB Channels, with names and colors from the mixer, run on real desks. Planned next:
        Pioneer DJM mixers. Others, such as the Behringer Wing and Allen &amp; Heath Qu and SQ, are being looked at. The
        list is under Supported mixers on the Features page.
      </>
    ),
  },
  {
    q: "Can I record an XR18 without a computer?",
    a: "Yes. The XR18 and MR18 send all 18 channels over USB to whatever is plugged in, and ShowRecorder makes that your iPhone or iPad. You only need a computer later, to mix the Stems. The guide to recording a gig without a laptop has the steps.",
    node: (
      <>
        Yes. The <a href="/mixers/xr18">XR18 and MR18</a> send all 18 channels over USB to whatever is plugged in, and
        ShowRecorder makes that your iPhone or iPad. You only need a computer later, to mix the Stems. The{" "}
        <a href="/guides/record-gig-without-laptop">guide to recording a gig without a laptop</a> has the steps.
      </>
    ),
  },
  {
    q: "Can I record a church service or a rehearsal?",
    a: "Yes. Save a Template for each room with its channel names and Pre-roll, start a Show from it in one tap, and tap the flag at each song or part of the service.",
  },
  {
    q: "Where do the files go?",
    a: "Each Show has a folder for each Take, with one WAV file per channel; with Pro, a report and a Reaper project too. Open them from Shows in the app or in the Files app (On My iPhone or On My iPad, ShowRecorder), or, with Pro, on your Drive, and share them with AirDrop.",
  },
  {
    q: "What happens when the Trial ends?",
    a: "The app goes back to Free: new Takes still record every USB Channel, on the Device, with generic names and up to 3 Markers per Take. A Take in progress is never stopped, and every Show you recorded stays open, with all its files. You can buy Pro at any time.",
  },
  {
    q: "How does ShowRecorder compare with other apps?",
    a: "Side by side with Manytrack Recorder, a laptop with Reaper or Mixbus, X-Live and Auria, with a line on when each of the others is the better pick. See the comparison page.",
    node: (
      <>
        Side by side with Manytrack Recorder, a laptop with Reaper or Mixbus, X-Live and Auria, with a line on when each
        of the others is the better pick. See the <a href="/compare">comparison page</a>.
      </>
    ),
  },
  {
    q: "Can my family use Pro?",
    a: "Yes. Pro is a one-time purchase, shared with Family Sharing and across your devices.",
  },
  {
    q: "Is there an Android version?",
    a: "Not yet. An Android version is being considered, not promised: it needs its own app and testing on Android phones. Leave your email in the form below the pricing, and pick Android, to hear if it happens.",
    node: (
      <>
        Not yet. An Android version is being considered, not promised: it needs its own app and testing on Android
        phones. <a href="#launch-email">Leave your email</a>, and pick Android, to hear if it happens.
      </>
    ),
  },
  {
    q: "Is there a Mac version?",
    a: `Yes, in the public TestFlight beta now. The App Store version (${newestRelease("App Store")?.version ?? "1.2"}) is for iPhone and iPad; the Mac is in the TestFlight beta until it comes to the Mac App Store.`,
  },
  {
    q: "What if the Drive is unplugged during a Take?",
    a: "Recording carries on to the Device. When the Drive comes back it rejoins, and after the Take the missing part is filled in from the Device Copy.",
  },
];

/* The home page, built with the taste kit (public/assets) to soundcheckplayer.app's plan, its sibling:
   type: software (page type software, site-kind software)
   deal: hero triptych; nav nav-mega; close close-word; footer footer-dark; rhythm dark-band (What you need on the
         inverse ground); buttons arrow; mark: the app's own icon; palette: SoundcheckPlayer's, with the record red of
         the app's icon and record button for its green, and the app's Sunlight look as the light theme; type Outfit,
         shared with soundcheckplayer.app
   moment: liquid-type, on the Show-Safe Promise
   Every claim on this page was checked against the app's code on main (1.3.x): App/ and Packages/. */
export default function Home() {
  return (
    <SitePage close={<Close />}>
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{
          __html: jsonLdScript(softwareApplicationJsonLd()),
        }}
      />
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdScript(faqPageJsonLd(faqs)) }} />
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdScript(webSiteJsonLd()) }} />
      {/* Hero (triptych, as on soundcheckplayer.app): the headline, a collage of the app's own screens that changes
          set every 2.8 s, and the App Store badge with the beta link and what works. */}
      <section id="top" className="hero hero--triptych" data-enter aria-labelledby="hero-title">
        <div className="wrap">
          <div className="hero-text grid hero__grid">
            <div className="span-3">
              <h1 id="hero-title">Multitrack every channel of your mixer</h1>
              <p className="hero__lead">
                Plug your mixer into an iPhone or iPad over USB and press record. Every channel becomes its own 24-bit
                WAV file, named from the mixer. No laptop at the gig.
              </p>
            </div>
            <div
              className="ly-collage span-6 start-4"
              role="img"
              aria-label="ShowRecorder's own screens: recording on iPad and iPhone; the Mixer Link, Markers and a Show on iPhone; the Sunlight look on iPhone and iPad."
            >
              <div className="ly-collage__set is-on">
                <Piece shot={SHOTS.heroIpad} style={{ left: "4%", top: "6%", width: "60%", height: "70.2%" }} />
                <Piece shot={SHOTS.heroPhone} style={{ left: "68%", top: "39%", width: "28%", height: "57%" }} />
                <div className="ly-piece pc-chip" style={{ left: "4%", top: "82%", width: "58%" }}>
                  <span className="on">Recording</span>
                  <span className="pc-chip__wide">Take 03 · 0:27</span>
                  <span>18 Stems</span>
                </div>
              </div>
              <div className="ly-collage__set" aria-hidden="true">
                <Piece shot={SHOTS.mixerLink} style={{ left: "4%", top: "6%", width: "28%", height: "57%" }} />
                <Piece shot={SHOTS.markers} style={{ left: "36%", top: "22%", width: "28%", height: "57%" }} />
                <Piece shot={SHOTS.show} style={{ left: "68%", top: "39%", width: "28%", height: "57%" }} />
              </div>
              <div className="ly-collage__set" aria-hidden="true">
                <Piece shot={SHOTS.sunlight} style={{ left: "4%", top: "6%", width: "28%", height: "57%" }} />
                <Piece shot={SHOTS.ipadSunlight} style={{ left: "36%", top: "25.8%", width: "60%", height: "70.2%" }} />
              </div>
            </div>
            <div className="span-3 start-10 hero__cta">
              <div className="hero-actions">
                <AppStoreBadge id="app-store-link" campaign="site-home" />
                <BetaLink />
              </div>
              <p className="compat">
                Records any class-compliant USB mixer or audio interface.{" "}
                {"Mixer Link adds channel names and colors from the "}
                <a href="/mixers/xr18">XR18 and MR18</a> and the <a href="/mixers/x32">X32 and M32</a>. Needs a USB-C
                iPhone 15 or later, or an iPad, on iOS 26.
              </p>
            </div>
          </div>
        </div>
      </section>

      <section id="how" className="section" aria-labelledby="how-title">
        <div className="wrap">
          <div className="section-head">
            <h2 id="how-title">
              Record a show in 3 steps. <span className="muted">Nothing to set up on a laptop.</span>
            </h2>
          </div>
          <div className="grid">
            {steps.map((s, i) => (
              <article key={s.title} className="card card--row card--open span-4 m-nolift">
                <span className="step-num">{i + 1}</span>
                <h3>{s.title}</h3>
                <p>{s.body}</p>
                <div className="panel panel--shot">
                  <Screenshot shot={s.shot} sizes={PHONE_SIZES} />
                </div>
              </article>
            ))}
          </div>
        </div>
      </section>

      <section id="files" className="section" aria-labelledby="files-title">
        <div className="wrap">
          <div className="grid grid--top">
            <h2 id="files-title" className="span-5">
              One WAV file per channel. <span className="muted">Named from the mixer.</span>
            </h2>
            <div className="span-6 start-7 stack-4">
              <p className="t-lead">
                Each Take writes a 24-bit Broadcast WAV for every USB Channel, all in step, at the mixer&apos;s 48 kHz
                or at 96 kHz with Pro where the interface offers it. Channel 3 arrives as{" "}
                <span className="file">03 Snare.wav</span>.
              </p>
              <a className="link" href="/docs/what-gets-recorded">
                See what gets recorded
              </a>
            </div>
          </div>
          <ShowWindow />
        </div>
      </section>

      {/* What you need (the light band, on the inverse ground, like the band on soundcheckplayer.app). */}
      <section id="need" className="section ground-inverse" aria-labelledby="need-title">
        <div className="wrap">
          <div className="grid grid--top">
            <div className="span-5 stack-6">
              <h2 id="need-title">What you need</h2>
              <p className="t-lead">
                A class-compliant USB mixer, an iPhone or iPad, and a cable. A USB drive is optional.
              </p>
              <ul className="facts">
                {needs.map((n) => (
                  <li key={n.title}>
                    <h3>{n.title}</h3>
                    <p>{n.body}</p>
                  </li>
                ))}
              </ul>
            </div>
            <div className="frame frame--split frame--mac span-6 start-7">
              <Screenshot shot={SHOTS.mac} sizes={WIDE_SIZES} />
            </div>
          </div>
        </div>
      </section>

      {/* The statement (the dealt moment, liquid-type, as on soundcheckplayer.app): the Show-Safe Promise. */}
      <section id="promise" className="section statement promise" aria-labelledby="promise-title">
        <div className="wrap">
          <p className="promise__label">
            <span className="rec-dot" aria-hidden="true" />
            The Show-Safe Promise
          </p>
          <div data-moment="liquid-type" className="section-head statement__head">
            <h2 id="promise-title" className="mo-lt__type promise__vow">
              A Take never stops, and your audio is never held back, because of a Trial, a limit or a license.
            </h2>
          </div>
          <div className="grid statement__body">
            <p className="t-lead span-6">
              Limits are checked only when you press record. Your past Shows are never locked.
            </p>
            <p className="t-lead span-6 start-7 muted">
              A recording stops when you stop it, or if every place it is writing to runs out of space. Nothing else
              ends a Take.
            </p>
          </div>
        </div>
      </section>

      <section id="features" className="section g2" aria-labelledby="features-title">
        <div className="wrap">
          <div>
            <div className="section-head">
              <h2 id="features-title">
                Made for the stage and the mix. <span className="muted">Free records every channel.</span>
              </h2>
            </div>
            <div className="grid">
              {shown.map((f) => (
                <article key={f.title} className="card card--row card--open span-4 m-nolift">
                  <h3>{f.title}</h3>
                  <p>{f.body}</p>
                  <div className="panel panel--shot">
                    <Screenshot shot={f.shot} sizes={PHONE_SIZES} />
                  </div>
                </article>
              ))}
            </div>
          </div>
          <div className="grid grid--top features__rest">
            <div className="watch span-5">
              {/* The Apple Watch app during a Take (docs/images/watch-remote-100-49mm.png, from the watch app). */}
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src="/images/watch-remote-49mm.png"
                width={422}
                height={514}
                loading="lazy"
                alt="The Apple Watch remote during a Take: Recording, 12:41, Take 03 with 2 Markers, a warning that the Drive is low on space, a yellow Marker button and the stop button."
              />
            </div>
            <ul className="facts span-6 start-7">
              {rows.map((r) => (
                <li key={r.title} className={r.more ? "card--more" : undefined}>
                  <h3>{r.title}</h3>
                  <p>{r.body}</p>
                </li>
              ))}
            </ul>
            <p className="span-6 start-7">
              <a className="link" href="/features">
                See every feature
              </a>
            </p>
          </div>
        </div>
      </section>

      <section id="soundcheckplayer" className="section" aria-labelledby="soundcheckplayer-title">
        <div className="wrap">
          <div className="grid grid--top">
            <div className="span-5 stack-6">
              <h2 id="soundcheckplayer-title">
                Then soundcheck with the Take. <span className="muted">Without the band.</span>
              </h2>
              <p className="t-lead">
                SoundcheckPlayer, from the maker of ShowRecorder, plays the tracks back from an iPhone or Mac into a
                mixer that takes them back over USB, each on its own channel. You switch the channels on the mixer by
                hand, from a list it shows. It is in testing now.
              </p>
              <p>
                <a className="btn btn--primary" href={soundcheckPlayerLink("home-section", "/virtual-soundcheck")}>
                  How a virtual soundcheck works
                  <Arrow />
                </a>
              </p>
            </div>
            <div className="panel panel--shot span-4 start-8">
              <Screenshot shot={SHOTS.soundcheckPlayer} sizes={PHONE_SIZES} />
            </div>
          </div>
        </div>
      </section>

      <section id="pricing" className="section" aria-labelledby="pricing-title">
        <div className="wrap">
          <div className="section-head">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src="/images/app-icon-256.png" width={64} height={64} alt="" className="pricing__icon" />
            <h2 id="pricing-title">Pricing</h2>
            <p>ShowRecorder is free to download. Try everything for 14 days, then keep Free or buy Pro once.</p>
          </div>
          <div className="grid plans">
            {plans.map((p) => (
              <div
                key={p.title}
                className={p.title === "Pro" ? "card card--plan span-4 is-featured" : "card card--plan span-4"}
              >
                <h3>{p.title}</h3>
                <p className="price">
                  {/* One flex item: the kit's .price is a flex row with a gap. */}
                  <span>
                    <PriceText text={p.price} />
                  </span>
                </p>
                <ul>
                  {p.items.map((item) => (
                    <li key={item}>
                      <PriceText text={item} />
                    </li>
                  ))}
                </ul>
              </div>
            ))}
          </div>
          <div className="grid pricing__foot">
            <p className="span-6 once">One-time purchase. No subscription.</p>
            <p className="span-6 start-7 buy">
              Buy Pro in the app: <strong>Settings › Pro</strong>. In the beta, buying Pro isn&apos;t charged, and the purchase
              isn&apos;t kept for the App Store version.{" "}
              <a href="/docs/pricing">Free, Trial and Pro in detail</a>
            </p>
          </div>
        </div>
      </section>

      <section id="email" className="section" aria-labelledby="email-title">
        <div className="wrap">
          <div className="grid grid--top">
            <div className="span-5 stack-6">
              <h2 id="email-title">Get ShowRecorder on the App Store</h2>
              <AppStoreBadge id="app-store-link-email" campaign="site-home-email" />
              <p className="price">{ctaNote(false)}</p>
              <p className="safe">A Take never stops because of a Trial, a limit or a license.</p>
              <SignupForm />
              <p className="hero-links">
                <a className="link" href="#need">
                  See what you need
                </a>
                <a className="link" href="/compare">
                  Compare with other ways to record
                </a>
              </p>
            </div>
            <div className="frame frame--split frame--ipad span-6 start-7">
              <Screenshot shot={SHOTS.ipadSunlight} sizes={WIDE_SIZES} />
            </div>
          </div>
        </div>
      </section>

      <section id="faq" className="section g2 questions" aria-labelledby="faq-title">
        <div className="wrap">
          <div>
            <div className="section-head">
              <h2 id="faq-title">Frequently asked questions</h2>
            </div>
            <FaqColumns items={faqs.slice(0, 6)} />
          </div>
          <div className="group">
            <FaqColumns items={faqs.slice(6)} />
            <div className="faq__more">
              <p>
                Still have a question? The docs answer it step by step, and the chat or{" "}
                <a href="/support">Support</a> gets you the developer.
              </p>
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src="/images/app-icon-256.png" width={56} height={56} alt="" className="faq__icon" />
              <a className="btn btn--primary" href="/docs">
                Read the docs
                <Arrow />
              </a>
            </div>
          </div>
        </div>
      </section>
    </SitePage>
  );
}

// The closing band, after the page body.
function Close() {
  return <GetBand campaign="site-home-footer" />;
}

// Answers open on load, in two columns (the kit's faq: no accordion).
function FaqColumns({ items }: { items: typeof faqs }) {
  const half = Math.ceil(items.length / 2);
  return (
    <div className="grid grid--top">
      {[items.slice(0, half), items.slice(half)].map((column, i) => (
        <div className={`faq span-6${i ? " start-7" : ""}`} key={i}>
          {column.map((f) => (
            <div className="faq__item" key={f.q}>
              <h3>{f.q}</h3>
              <p>{f.node ?? <PriceText text={f.a} />}</p>
            </div>
          ))}
        </div>
      ))}
    </div>
  );
}

// One screen in the hero's collage, set by percent (the kit's .ly-piece): the Dark picture, and the Sunlight one for
// the light theme.
type CollageShot = { dark: { src: string }; light: { src: string } };
function Piece({ shot, style }: { shot: CollageShot; style: CSSProperties }) {
  return (
    <div className="ly-piece pc-shot" style={style}>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img className="only-dark" src={shot.dark.src} alt="" loading="eager" />
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img className="only-light" src={shot.light.src} alt="" loading="eager" />
    </div>
  );
}
