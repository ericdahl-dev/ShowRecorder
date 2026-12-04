import { AppStoreBadge } from "@/components/AppStoreBadge";
import { BetaLink } from "@/components/BetaLink";
import { Mark } from "@/components/Mark";
import { Screenshot } from "@/components/Screenshot";
import type { Shot } from "@/lib/screenshots";
import { ctaNote, type AppStoreCampaign } from "@/lib/site";

// The hero of a mixer page (#482), the kit's split hero: the mixer's name, the h1, what you get, the call to action
// with the line on what happens after it, and the app's own screen on the right, with one line about it.
export function MixerHero({
  eyebrow,
  title,
  lede,
  campaign,
  beta = false,
  shot,
  note,
}: {
  eyebrow: string;
  title: string;
  lede: string;
  campaign: AppStoreCampaign;
  beta?: boolean;
  shot?: { dark: Shot; light: Shot };
  note?: string;
}) {
  const phone = shot?.dark.device === "phone";
  return (
    <section id="top" aria-labelledby="hero-title" className="hero hero--split mixer-hero" data-enter>
      <div className="wrap">
        <div className="hero-text grid hero__grid">
          <div className="hero__text span-6">
            <p className="eyebrow">
              <Mark />
              {eyebrow}
            </p>
            <h1 id="hero-title">{title}</h1>
            <p className="lede">{lede}</p>
            <div className="hero-actions">
              <AppStoreBadge id="app-store-link" campaign={campaign} beta={beta} />
              {beta ? null : <BetaLink />}
            </div>
            <p className="price">{ctaNote(beta)}</p>
          </div>
          {shot ? (
            <div className={`hero__media span-5 start-8 hero-shot${phone ? " hero-shot--phone" : ""}`}>
              <Screenshot
                shot={shot}
                sizes={phone ? "(min-width: 1024px) 300px, 60vw" : "(min-width: 1024px) 560px, 100vw"}
                priority
              />
              <div className="ly-float">
                <div className="ly-float__row">
                  <span className="ly-live">{phone ? "Files" : "Recording"}</span>
                </div>
                <div className="ly-float__title">{note}</div>
              </div>
            </div>
          ) : null}
        </div>
      </div>
    </section>
  );
}
