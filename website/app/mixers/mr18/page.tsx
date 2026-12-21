import { GetBand } from "@/components/GetBand";
import { MixerFaq } from "@/components/MixerFaq";
import { MixerHero } from "@/components/MixerHero";
import { SitePage } from "@/components/SitePage";
import { PAGES, pageMetadata } from "@/lib/metadata";
import { SHOTS } from "@/lib/screenshots";
import { MR18_FAQS } from "@/lib/mixerFaqs";
import { breadcrumbJsonLd, faqPageJsonLd, jsonLdScript, mixerApplicationJsonLd } from "@/lib/structuredData";
import Content from "./content.mdx";

export const metadata = pageMetadata(PAGES.mixersMR18);

// A mixer landing page (#482): the hero with the call to action, the body (content.mdx), and the shared closing band.
export default function MR18Page() {
  return (
    <SitePage close={<Close />}>
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{
          __html: jsonLdScript(mixerApplicationJsonLd(PAGES.mixersMR18)),
        }}
      />
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{
          __html: jsonLdScript(breadcrumbJsonLd("MR18", PAGES.mixersMR18.path)),
        }}
      />
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{
          __html: jsonLdScript(faqPageJsonLd(MR18_FAQS)),
        }}
      />
      <MixerHero
        campaign="site-mr18"
        shot={SHOTS.heroIpad}
        note="18 USB Channels, each named from the MR18"
        eyebrow="Midas MR18"
        title="MR18 multitrack recording on iPhone and iPad"
        lede="All 18 USB Channels straight to your iPhone or iPad: one WAV file per channel, named after the channel on the mixer. No laptop at the show."
      />
      <Content />
      <MixerFaq faqs={MR18_FAQS} />
    </SitePage>
  );
}

// The closing band, after the page body.
function Close() {
  return <GetBand title="Record your MR18" campaign="site-mr18-footer" />;
}
