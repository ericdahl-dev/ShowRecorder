import type { ReactNode } from "react";
import { trackAttrs } from "@/lib/analytics";
import { ChatBubble } from "@/components/ChatBubble";
import { GetBand } from "@/components/GetBand";
import { CONTACT_EMAIL, FACEBOOK_URL, ISSUES_URL, REPO_URL, SITE_NAME, SOUNDCHECKPLAYER_URL, TRADEMARK_LINE } from "@/lib/site";

// The close and the footer as one last screen, the kit's footer.closing (close-word and footer-dark, dealt): row 1 the
// page's close (`close`, a GetBand with the page's own App Store campaign; the site-footer one by default), row 2 the
// links and the legal lines. Every page renders it after its <main> (components/SitePage.tsx).
export function Footer({ close }: { close?: ReactNode }) {
  return (
    <footer className="footer closing footer--dark ground-inverse site-footer" aria-labelledby="get-title">
      <div className="wrap">
        {close ?? <GetBand campaign="site-footer" />}
        <div className="closing__links">
          <div className="grid">
            <div className="span-4 stack-4">
              <a className="nav__logo footer__logo" href="/" data-current-match="" suppressHydrationWarning>
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img src="/images/app-icon-256.png" width={28} height={28} alt="" className="nav__icon" />
                {SITE_NAME}
              </a>
              <p className="footer__lede">
                Multitrack recording from your mixer to your iPhone or iPad. By Eric Dahl, who also makes{" "}
                <a href={SOUNDCHECKPLAYER_URL}>SoundcheckPlayer</a>.
              </p>
            </div>
            <nav className="span-2 start-5 footer__col" aria-label="Product">
              <h3>Product</h3>
              <ul className="footer-links">
                <li>
                  <a href="/features" data-current-match="" suppressHydrationWarning>
                    Features
                  </a>
                </li>
                <li>
                  <a href="/docs/pricing" data-current-match="" suppressHydrationWarning>
                    Pricing
                  </a>
                </li>
                <li>
                  <a href="/compare" data-current-match="" suppressHydrationWarning>
                    Compare
                  </a>
                </li>
                <li>
                  <a href="/changelog" data-current-match="" suppressHydrationWarning>
                    What&apos;s new
                  </a>
                </li>
              </ul>
            </nav>
            <nav className="span-2 footer__col" aria-label="Supported mixers">
              <h3>By mixer</h3>
              <ul className="footer-links">
                <li>
                  <a href="/mixers/xr18" data-current-match="" suppressHydrationWarning>
                    XR18 and MR18
                  </a>
                </li>
                <li>
                  <a href="/mixers/x32" data-current-match="" suppressHydrationWarning>
                    X32 and M32
                  </a>
                </li>
                <li>
                  <a href="/guides/record" data-current-match="" suppressHydrationWarning>
                    Recording guides
                  </a>
                </li>
              </ul>
            </nav>
            <nav className="span-2 footer__col" aria-label="Help">
              <h3>Help</h3>
              <ul className="footer-links">
                <li>
                  <a href="/docs" data-current-match="" suppressHydrationWarning>
                    Docs
                  </a>
                </li>
                <li>
                  <a href="/support" data-current-match="" suppressHydrationWarning>
                    Support
                  </a>
                </li>
                <li>
                  <a href={ISSUES_URL}>Report a problem</a>
                </li>
                <li>
                  <a href={`mailto:${CONTACT_EMAIL}`} {...trackAttrs("contact_email_clicked")}>
                    Email
                  </a>
                </li>
              </ul>
            </nav>
            <nav className="span-2 footer__col" aria-label="More">
              <h3>More</h3>
              <ul className="footer-links">
                <li>
                  <a href={SOUNDCHECKPLAYER_URL}>SoundcheckPlayer</a>
                </li>
                <li>
                  <a href={FACEBOOK_URL}>Facebook</a>
                </li>
                <li>
                  <a href={REPO_URL}>Source on GitHub</a>
                </li>
                <li>
                  <a href="/privacy" data-current-match="" suppressHydrationWarning>
                    Privacy
                  </a>
                </li>
              </ul>
            </nav>
          </div>
          <div className="footer__legal">
            <p className="legal">{TRADEMARK_LINE}</p>
            <p className="legal">Copyright 2026 Eric Dahl</p>
          </div>
        </div>
      </div>
      <ChatBubble />
    </footer>
  );
}
