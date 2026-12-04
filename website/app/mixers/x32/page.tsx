import { GetBand } from "@/components/GetBand";
import { MixerFaq } from "@/components/MixerFaq";
import { MixerHero } from "@/components/MixerHero";
import { SitePage } from "@/components/SitePage";
import { PAGES, pageMetadata } from "@/lib/metadata";
import { SHOTS } from "@/lib/screenshots";
import { X32_FAQS } from "@/lib/mixerFaqs";
import { breadcrumbJsonLd, faqPageJsonLd, jsonLdScript, mixerApplicationJsonLd } from "@/lib/structuredData";
import Content from "./content.mdx";

export const metadata = pageMetadata(PAGES.mixersX32);

// A mixer landing page (#482): the hero with the call to action, the body (content.mdx), and the shared closing band.
export default function X32Page() {
  return (
    <SitePage close={<Close />}>
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{
          __html: jsonLdScript(mixerApplicationJsonLd(PAGES.mixersX32)),
        }}
      />
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{
          __html: jsonLdScript(breadcrumbJsonLd("X32 and M32", PAGES.mixersX32.path)),
        }}
      />
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{
          __html: jsonLdScript(faqPageJsonLd(X32_FAQS)),
        }}
      />
      <MixerHero
        campaign="site-x32"
        shot={SHOTS.x32Files}
        note="32 files named from the mixer, made against an X32 emulator"
        eyebrow="Behringer X32 and Midas M32"
        title="X32 and M32 multitrack recording on iPhone and iPad"
        lede="Every USB Channel of the mixer straight to your iPhone or iPad: one WAV file per channel, named after the channel on the mixer. No laptop at front of house."
      />
      <Content />
      <MixerFaq faqs={X32_FAQS} />
    </SitePage>
  );
}

// The closing band, after the page body.
function Close() {
  return (
    <GetBand title="Record your X32 or M32" campaign="site-x32-footer">
      X32 and M32 recording is in ShowRecorder on the App Store. Try it at a rehearsal first, and tell us how it goes.
    </GetBand>
  );
}
