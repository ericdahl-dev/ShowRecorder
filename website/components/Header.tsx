import { trackAttrs } from "@/lib/analytics";
import { BEST_APP_GUIDE, GUIDES_HUB, MIXER_GUIDES, TAP_POINT_GUIDE } from "@/lib/mixerGuides";
import { NAV, SITE_NAME, appStoreLink } from "@/lib/site";
import { PriceBanner } from "@/components/PriceBanner";

const Chev = () => (
  <svg className="chev" viewBox="0 0 12 12" aria-hidden="true">
    <path
      d="M3 4.5l3 3 3-3"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.5"
      strokeLinecap="round"
      strokeLinejoin="round"
    />
  </svg>
);

// The kit's drawn arrow, the last child of a primary button.
export const Arrow = () => (
  <svg className="m-arrow" viewBox="0 0 12 12" aria-hidden="true">
    <path className="m-arrow__stem" d="M1 6h8" />
    <path className="m-arrow__head" d="M4.5 2.5 8 6l-3.5 3.5" />
  </svg>
);

// One link in a panel column: the name, and what it is in one gray line.
function MenuLink({ href, name, line }: { href: string; name: string; line: string }) {
  return (
    <a href={href}>
      {name}
      <span>{line}</span>
    </a>
  );
}

// The panel under a word (the kit's nav-mega): two link columns and one picture card.
function FeaturesMenu() {
  return (
    <div className="nav__menu">
      <div className="wrap grid">
        <div className="menu-col span-3">
          <p className="t-label">Record</p>
          <MenuLink href="/features#recording" name="Every channel" line="One WAV file per USB Channel" />
          <MenuLink href="/features#names-and-mixer" name="Names and colors" line="Read from the mixer" />
          <MenuLink href="/features#copies" name="A second copy" line="On a USB drive as you record" />
        </div>
        <div className="menu-col span-3">
          <p className="t-label">Get going</p>
          <a href="/docs/getting-started" data-home-href="/#need" suppressHydrationWarning>
            Setup
            <span>What you need, step by step</span>
          </a>
          <a href="/support" data-home-href="/#faq" suppressHydrationWarning>
            FAQ
            <span>Short answers to common asks</span>
          </a>
          <MenuLink href="/features#beta" name="In the beta" line="Try new features early" />
        </div>
        <a className="menu-card span-3 start-10" href="/features#after-the-show">
          <div className="panel">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img
              className="frame__img menu-card__shot"
              src="/images/iphone-dark-04-show.jpg"
              alt="A Show with four Takes, each with its Markers and its 18 Stems."
              loading="lazy"
            />
          </div>
          <span className="t-card">Ready for your DAW</span>
          <span className="t-small muted">A Show report and a Reaper project</span>
        </a>
      </div>
    </div>
  );
}

function MixersMenu() {
  return (
    <div className="nav__menu">
      <div className="wrap grid">
        <div className="menu-col span-3">
          <p className="t-label">By mixer</p>
          <MenuLink href="/mixers/xr18" name="XR18 and MR18" line="18 channels, named for you" />
          <MenuLink href="/mixers/x32" name="X32 and M32" line="32 channels from the USB card" />
          <MenuLink href="/features#mixers" name="Supported mixers" line="What works, what is planned" />
        </div>
        <div className="menu-col span-3">
          <p className="t-label">Guides</p>
          <MenuLink href={GUIDES_HUB} name="Recording guides" line={`Step by step for ${MIXER_GUIDES.length} mixers`} />
          <MenuLink href={TAP_POINT_GUIDE} name="Pre or post fader" line="Which tap point to record" />
          <MenuLink href={BEST_APP_GUIDE} name="Choosing an app" line="Recorders for iPhone compared" />
        </div>
        <a className="menu-card span-3 start-10" href="/mixers/x32">
          <div className="panel">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img
              className="frame__img menu-card__shot"
              src="/images/iphone-dark-x32-files.jpg"
              alt="A recording of 32 USB Channels from an X32, its files named from the mixer."
              loading="lazy"
            />
          </div>
          <span className="t-card">Record an X32 or M32</span>
          <span className="t-small muted">Every file named from the mixer</span>
        </a>
      </div>
    </div>
  );
}

// The header on every page: the kit's fixed nav bar (nav-mega, dealt). The app icon and the name, six words, the
// Sunlight toggle and Get the app. Features and Guides open a panel; a click on either word goes to its page.
// Internal links are plain <a> on purpose: every click is a full page load, so the inline script in lib/theme.ts
// marks the current word on each page and, on the home page, swaps in the home sections (data-home-href).
export function Header() {
  return (
    <header className="nav">
      <div className="wrap nav__bar">
        <a className="skip-link" href="#main">
          Skip to content
        </a>
        <a className="nav__logo" href="/" data-current-match="" suppressHydrationWarning>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/images/app-icon-256.png" width={28} height={28} alt="" className="nav__icon" />
          {SITE_NAME}
        </a>
        <nav className="nav__links" aria-label="Main">
          {NAV.map((item) => (
            <div className="nav__item" key={item.label}>
              <a
                className="nav__link"
                href={item.href}
                data-home-href={item.home}
                data-current-match={item.href === "/docs" ? "prefix" : ""}
                suppressHydrationWarning
              >
                {item.label}
                {item.menu ? <Chev /> : null}
              </a>
              {item.menu === "features" ? <FeaturesMenu /> : null}
              {item.menu === "mixers" ? <MixersMenu /> : null}
            </div>
          ))}
        </nav>
        <div className="nav__actions">
          {/* Wired up by the inline script in lib/theme.ts; hidden when scripts do not run. */}
          <button
            type="button"
            id="theme-toggle"
            className="theme-toggle"
            aria-pressed="false"
            aria-label="Sunlight appearance"
            title="Sunlight appearance"
            suppressHydrationWarning
          >
            <svg
              aria-hidden="true"
              width="20"
              height="20"
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              strokeWidth="2"
              strokeLinecap="round"
            >
              <circle cx="12" cy="12" r="4.5" />
              <path d="M12 2v2.5M12 19.5V22M2 12h2.5M19.5 12H22M4.9 4.9l1.8 1.8M17.3 17.3l1.8 1.8M4.9 19.1l1.8-1.8M17.3 6.7l1.8-1.8" />
            </svg>
          </button>
          <a
            className="btn btn--primary"
            href={appStoreLink("site-nav") ?? "/"}
            {...trackAttrs("app_store_clicked", "app_store")}
          >
            Get the app
            <Arrow />
          </a>
        </div>
        <button className="nav__toggle" type="button" aria-expanded="false" aria-label="Menu">
          <svg width="18" height="18" viewBox="0 0 18 18" aria-hidden="true">
            <path d="M2 5h14M2 13h14" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" />
          </svg>
        </button>
      </div>
      {/* After the bar in the DOM, so Skip to content stays the first tab stop; the CSS pins it to the top. */}
      <PriceBanner />
    </header>
  );
}
