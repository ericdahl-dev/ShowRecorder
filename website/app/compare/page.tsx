import { GetBand } from "@/components/GetBand";
import { SitePage } from "@/components/SitePage";
import { PriceText } from "@/components/PriceText";
import { AS_OF, COMPARE_FAQS, PRODUCTS, ROWS } from "@/lib/compare";
import { pageMetadata } from "@/lib/metadata";
import { faqPageJsonLd, jsonLdScript } from "@/lib/structuredData";

export const metadata = pageMetadata({
  path: "/compare",
  title: "ShowRecorder vs Manytrack, Reaper, X-Live and Auria",
  description: "How ShowRecorder compares with Manytrack Recorder, a laptop with Reaper or Mixbus, X-Live and Auria, and when to pick each of the others.",
});

// A fair, dated comparison (#704). Content: lib/compare.ts, which records where each claim comes from.
export default function ComparePage() {
  const others = PRODUCTS.filter((p) => p.id !== "showrecorder");
  return (
    <SitePage close={<Close />}>
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{ __html: jsonLdScript(faqPageJsonLd(COMPARE_FAQS)) }}
      />
      <section id="top" className="doc-intro compare-page" aria-labelledby="compare-h1">
        <div className="wrap">
          <header className="features-head">
            <h1 id="compare-h1">ShowRecorder compared with the other ways to record a mixer</h1>
            <p className="lede">
              Four other ways to get every channel of a mixer onto a recording, side by side with ShowRecorder, as of{" "}
              {AS_OF}. Each one has a line on when it is the better pick.
            </p>
            <p className="features-links">
              A row that says a listing does not mention something means we could not find it on the page we read, not
              that the product lacks it. Check the maker&apos;s page before you buy.
            </p>
          </header>
        </div>
      </section>

      <section aria-labelledby="table-title" className="feature-group">
        <div className="wrap">
          <div className="section-head">
            <h2 id="table-title">Side by side, as of {AS_OF}</h2>
          </div>
          <div className="compare-scroll" role="region" aria-labelledby="table-title" tabIndex={0}>
            <table className="compare-table" role="table">
              <caption className="sr-only">
                ShowRecorder compared with the other ways to record a mixer, as of {AS_OF}
              </caption>
              <thead role="rowgroup">
                <tr role="row">
                  <td role="cell" />
                  {PRODUCTS.map((p) => (
                    <th key={p.id} scope="col" role="columnheader">
                      {p.name}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody role="rowgroup">
                {ROWS.map((row) => (
                  <tr key={row.label} role="row">
                    <th scope="row" role="rowheader">
                      {row.label}
                    </th>
                    {PRODUCTS.map((p) => (
                      <td key={p.id} role="cell" data-product={p.name}>
                        <PriceText text={row.cells[p.id]} />
                      </td>
                    ))}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      </section>

      <section aria-labelledby="pick-title" className="feature-group ground-surface">
        <div className="wrap">
          <div className="section-head">
            <h2 id="pick-title">When to pick the other one</h2>
            <p>These are good tools. Here is when each of them suits you better than ShowRecorder does.</p>
          </div>
          <ul className="cards">
            {others.map((p) => (
              <li key={p.id} className="card">
                <h3>{p.name}</h3>
                <p>{p.pickIt}</p>
              </li>
            ))}
          </ul>
          <p className="mixers-ask">{PRODUCTS[0].pickIt}</p>
        </div>
      </section>

      <section id="faq" aria-labelledby="faq-title" className="feature-group">
        <div className="wrap">
          <div className="section-head">
            <h2 id="faq-title">Questions</h2>
          </div>
          <div className="faq">
            {COMPARE_FAQS.map((f) => (
              <div className="faq__item" key={f.q}>
                <h3>{f.q}</h3>
                <p>
                  <PriceText text={f.a} />
                </p>
              </div>
            ))}
          </div>
        </div>
      </section>
    </SitePage>
  );
}

// The closing band, after the page body.
function Close() {
  return <GetBand title="Try ShowRecorder" campaign="site-compare-footer" />;
}
