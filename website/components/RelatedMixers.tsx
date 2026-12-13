import { GUIDES_HUB, familyOf, guideBySlug, guideFamilies, guideName } from "@/lib/mixerGuides";

// "Related mixers" at the end of every mixer guide (audit 2026-12-12, item 4), built from MIXER_GUIDES: the other
// guides in the mixer's own family, each with its short facts, then the other makers' guides on one line each, then
// the hub. Guides used to get a single internal link, from the hub.
export function RelatedMixers({ slug }: { slug: string }) {
  const guide = guideBySlug(slug);
  if (!guide) throw new Error(`No mixer guide "${slug}" in MIXER_GUIDES`);
  const families = guideFamilies();
  const own = families.find((f) => f.family === familyOf(guide))!.guides.filter((g) => g !== guide);
  const others = families.filter((f) => f.family !== familyOf(guide));
  return (
    <section aria-labelledby="related-mixers-title" className="doc-section related-mixers">
      <div className="wrap">
        <h2 id="related-mixers-title">Related mixers</h2>
        {own.length ? (
          <>
            <h3>More {familyOf(guide)} guides</h3>
            <ul className="related-mixers-own">
              {own.map((g) => (
                <li key={g.slug}>
                  <a href={g.path}>{guideName(g)}</a>
                  <p>{g.pick}</p>
                </li>
              ))}
            </ul>
          </>
        ) : null}
        <h3>Other makers</h3>
        <dl className="related-mixers-others">
          {others.map((f) => (
            <div key={f.family}>
              <dt>{f.family}</dt>
              <dd>
                {f.guides.map((g, i) => (
                  <span key={g.slug}>
                    {i ? ", " : null}
                    <a href={g.path}>{guideName(g)}</a>
                  </span>
                ))}
              </dd>
            </div>
          ))}
        </dl>
        <p className="related-mixers-hub">
          Every mixer side by side, with what it records: <a href={GUIDES_HUB}>mixer recording guides</a>
        </p>
      </div>
    </section>
  );
}
