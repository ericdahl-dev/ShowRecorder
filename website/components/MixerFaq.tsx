import type { Faq } from "@/lib/mixerFaqs";

// The questions at the end of a mixer page (#704). The page's FAQPage JSON-LD (lib/structuredData.ts) is built
// from the same list, so the structured data matches what is shown.
export function MixerFaq({ faqs }: { faqs: readonly Faq[] }) {
  return (
    <section aria-labelledby="mixer-faq-title" className="doc-section ground-surface mixer-faq">
      <div className="wrap">
        <h2 id="mixer-faq-title">Frequently asked questions</h2>
        <div className="faq">
          {faqs.map((f) => (
            <div className="faq__item" key={f.q}>
              <h3>{f.q}</h3>
              <p>{f.a}</p>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}
