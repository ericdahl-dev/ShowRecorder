import { trackAttrs } from "@/lib/analytics";
import type { ReactNode } from "react";
import { AppStoreBadge } from "@/components/AppStoreBadge";
import { CONTACT_EMAIL, SITE_NAME, ctaNote, type AppStoreCampaign } from "@/lib/site";

// The close, row 1 of the footer on every page (the kit's close-word, dealt; #482): a heading, a line on where to get
// the app, the same App Store slot as the hero with this page's campaign, then the name set across the page.
export function GetBand({
  title = "Record your next Show",
  campaign,
  beta = false,
  children,
}: {
  title?: string;
  campaign: AppStoreCampaign;
  beta?: boolean;
  children?: ReactNode;
}) {
  return (
    <div className="closing__cta close--word" id="get">
      <div className="section-head--split">
        <div className="stack-4">
          <h2 id="get-title">{title}</h2>
          <p className="t-lead">{children ?? `${SITE_NAME} is on the App Store for iPhone and iPad.`}</p>
          <p className="close__note">
            {ctaNote(beta)} Questions? Email{" "}
            <a href={`mailto:${CONTACT_EMAIL}`} {...trackAttrs("contact_email_clicked")}>
              {CONTACT_EMAIL}
            </a>
            .
          </p>
        </div>
        <AppStoreBadge id="app-store-link-footer" campaign={campaign} beta={beta} />
      </div>
      <p className="close__word" aria-hidden="true">
        {SITE_NAME}
      </p>
    </div>
  );
}
