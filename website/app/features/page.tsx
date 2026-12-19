import { trackAttrs } from "@/lib/analytics";
import { featureGroups, inBetaFeatures } from "@/lib/features";
import { considering, inBeta, planned, worksNow } from "@/lib/mixers";
import { guideBySlug, guideName } from "@/lib/mixerGuides";
import { CONTACT_EMAIL, PRO_PRICE_TEXT, TESTFLIGHT_URL } from "@/lib/site";
import { PAGES, pageMetadata } from "@/lib/metadata";
import { Screenshot } from "@/components/Screenshot";
import { SitePage } from "@/components/SitePage";
import { PriceText } from "@/components/PriceText";
import { newestRelease } from "@/lib/changelog";
import { SHOTS } from "@/lib/screenshots";

export const metadata = pageMetadata(PAGES.features);

// The App Store version's major and minor number ("1.2"), from the changelog, so the beta section never names an old one.
const APP_STORE_VERSION = (newestRelease("App Store")?.version ?? "1.2").split(".").slice(0, 2).join(".");

// Every feature, grouped, each marked Free or Pro in words (not color alone).
// Content: lib/features.ts (each entry cites the app source it was checked against).

function Tier({ tier }: { tier: "free" | "pro" }) {
  return <span className={`tier tier--${tier}`}>{tier === "pro" ? "Pro" : "Free"}</span>;
}

export default function FeaturesPage() {
  return (
    <SitePage doc>
      <section id="top" className="doc-intro features-page" aria-labelledby="features-h1">
        <div className="wrap grid grid--top">
          <header className="features-head span-7">
            <h1 id="features-h1">Features and supported mixers</h1>
            <p className="lede">
              Everything ShowRecorder does on your iPhone or iPad, grouped by what it is for. Each feature says whether
              it is in Free or comes with Pro.
            </p>
            <dl className="tier-key">
              <div>
                <dt>
                  <Tier tier="free" />
                </dt>
                <dd>In the free download, for everyone.</dd>
              </div>
              <div>
                <dt>
                  <Tier tier="pro" />
                </dt>
                <dd>
                  <PriceText text={`With Pro, a one-time ${PRO_PRICE_TEXT} at its launch price, and during the 14-day Trial.`} />
                </dd>
              </div>
            </dl>
            <p className="features-links">
              What each plan includes is in <a href="/docs/pricing">Pricing</a>. Prices are on the{" "}
              <a href="/#pricing">home page</a>.
            </p>
            <nav aria-label="Feature groups" className="group-jump">
              <ul>
                {featureGroups.map((g) => (
                  <li key={g.id}>
                    <a href={`#${g.id}`}>{g.title}</a>
                  </li>
                ))}
                <li>
                  <a href="#beta">In the beta</a>
                </li>
                <li>
                  <a href="#mixers">Supported mixers</a>
                </li>
              </ul>
            </nav>
          </header>
          <div className="doc-intro__shot span-4 start-9">
            <Screenshot shot={SHOTS.heroPhone} sizes="(min-width: 1024px) 320px, 70vw" priority />
          </div>
        </div>
      </section>

      {featureGroups.map((group, i) => (
        <section
          key={group.id}
          id={group.id}
          aria-labelledby={`${group.id}-title`}
          className={i % 2 === 0 ? "feature-group ground-surface" : "feature-group"}
        >
          <div className="wrap">
            <div className="section-head">
              <h2 id={`${group.id}-title`}>{group.title}</h2>
              {group.intro ? <p>{group.intro}</p> : null}
            </div>
            <ul className="cards cards--3">
              {group.features.map((f) => (
                <li key={f.title} className={`card feature feature--${f.tier}`}>
                  <div className="feature-top">
                    <h3>{f.title}</h3>
                    <Tier tier={f.tier} />
                  </div>
                  <p>{f.body}</p>
                </li>
              ))}
            </ul>
          </div>
        </section>
      ))}

      <section id="beta" aria-labelledby="beta-title" className="feature-group ground-surface">
        <div className="wrap">
          <div className="section-head">
            <h2 id="beta-title">In the beta</h2>
            <p>
              Everything above is in ShowRecorder {APP_STORE_VERSION} on the App Store. These are in the public
              TestFlight beta only.
              {TESTFLIGHT_URL ? (
                <>
                  {" "}
                  <a href={TESTFLIGHT_URL} {...trackAttrs("join_beta_clicked", "testflight")}>
                    Join the beta
                  </a>{" "}
                  to try them.
                </>
              ) : null}
            </p>
          </div>
          <ul className="cards cards--3">
            {inBetaFeatures.map((f) => (
              <li key={f.title} className="card feature">
                <div className="feature-top">
                  <h3>{f.title}</h3>
                  <span className="tier tier--beta">{f.tier === "pro" ? "In beta, Pro" : "Beta"}</span>
                </div>
                <p>{f.body}</p>
              </li>
            ))}
          </ul>
        </div>
      </section>

      <section id="mixers" aria-labelledby="mixers-title" className="feature-group">
        <div className="wrap">
          <div className="section-head">
            <h2 id="mixers-title">Supported mixers</h2>
            <p>
              What works in the App Store version, what is planned next, and what is being looked at. Planned support
              has no dates yet.
            </p>
          </div>
          <h3 className="mixers-sub">Works now</h3>
          <ul className="cards cards--3">
            {worksNow.map((m) => (
              <li key={m.name} className="card">
                <h3>{m.href ? <a href={m.href}>{m.name}</a> : m.name}</h3>
                <p>{m.body}</p>
                <GuideLinks slugs={m.guides} />
              </li>
            ))}
          </ul>
          {inBeta.length > 0 && (
            <>
              <h3 className="mixers-sub">In the public beta</h3>
              <ul className="cards cards--3">
                {inBeta.map((m) => (
                  <li key={m.name} className="card">
                    <h3>{m.href ? <a href={m.href}>{m.name}</a> : m.name}</h3>
                    <p>{m.body}</p>
                  </li>
                ))}
              </ul>
            </>
          )}
          <h3 className="mixers-sub">Planned</h3>
          <ol className="cards cards--3">
            {planned.map((m) => (
              <li key={m.name} className="card">
                <h3>{m.name}</h3>
                <p>{m.body}</p>
              </li>
            ))}
          </ol>
          <h3 className="mixers-sub">Being looked at</h3>
          <p className="mixers-note">
            Not promised. Each one needs USB audio that an iPhone or iPad accepts without a driver, and that is being
            checked mixer by mixer. Where a mixer has a recording guide, it shows how that mixer records today without ShowRecorder, such as to a computer.
          </p>
          <ul className="mixers-considering">
            {considering.map((m) => (
              <li key={m.name}>
                {m.name}
                <GuideLinks slugs={m.guides} />
              </li>
            ))}
          </ul>
          <p className="mixers-ask">
            Using another mixer? Tell us which at{" "}
            <a href={`mailto:${CONTACT_EMAIL}`} {...trackAttrs("contact_email_clicked")}>
              {CONTACT_EMAIL}
            </a>
            . It helps decide what comes next.
          </p>
          <p className="mixers-ask">
            Choosing between recorders? See how ShowRecorder <a href="/compare">compares with other apps</a>.
          </p>
        </div>
      </section>
    </SitePage>
  );
}

// "Recording guide: Behringer X32, Midas M32" under a mixer's name, linking the guides of the mixers it names (audit
// 2026-12-12), each with its maker and model as the link text.
function GuideLinks({ slugs }: { slugs?: readonly string[] }) {
  const guides = (slugs ?? []).map((s) => guideBySlug(s)).filter((g) => g !== undefined);
  if (!guides.length) return null;
  return (
    <span className="mixer-guides">
      {guides.length > 1 ? "Recording guides: " : "Recording guide: "}
      {guides.map((g, i) => (
        <span key={g.slug}>
          {i ? ", " : null}
          <a href={g.path}>{guideName(g)}</a>
        </span>
      ))}
    </span>
  );
}
