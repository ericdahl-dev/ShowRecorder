import { GuideJsonLd } from "@/components/GuideJsonLd";
import { MixerFaq } from "@/components/MixerFaq";
import { RelatedMixers } from "@/components/RelatedMixers";
import { PAGES, pageMetadata } from "@/lib/metadata";
import { PIONEER_DJM_GUIDE_FAQS } from "@/lib/mixerGuides";
import Content from "./content.mdx";

export const metadata = pageMetadata(PAGES.guidePioneerDjm);

// The Pioneer DJ DJM recording guide (#1089): the shared guide data, the body (content.mdx), then the questions,
// which the FAQPage data repeats.
export default function PioneerDjmGuidePage() {
  return (
    <>
      <GuideJsonLd slug="pioneer-djm" />
      <Content />
      <MixerFaq faqs={PIONEER_DJM_GUIDE_FAQS} />
      <RelatedMixers slug="pioneer-djm" />
    </>
  );
}
