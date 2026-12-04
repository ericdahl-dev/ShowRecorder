import type { ReactNode } from "react";
import { Footer } from "@/components/Footer";

// Every page's frame under the header: its <main>, then the footer with the page's close (the kit's shell: header.nav,
// main, footer.closing). `close` is a GetBand with the page's own App Store campaign; without one the footer's default.
// `doc` marks a page of running text (docs, guides, the changelog), whose sections grow with their words instead of
// filling one or two screens.
export function SitePage({ children, close, doc = false }: { children: ReactNode; close?: ReactNode; doc?: boolean }) {
  return (
    <>
      <main id="main" tabIndex={-1} className={doc ? "page-doc" : undefined}>
        {children}
      </main>
      <Footer close={close} />
    </>
  );
}
