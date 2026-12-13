import type { MDXComponents } from "mdx/types";
import type { ComponentProps } from "react";
import { pageHeadingId, textOf } from "@/lib/headingId";

// Required by @next/mdx in the App Router. Every MDX page (privacy, support, docs) renders inside
// this wrapper, so its prose styling (.doc in globals.css) lives in one place.
// Its h2 and h3 headings get ids from their text, or a kept id (lib/headingId.ts), so links like (#x32-tap-points) reach them.
export function useMDXComponents(components: MDXComponents): MDXComponents {
  return {
    wrapper: ({ children }) => (
      <section className="doc-section">
        <div className="wrap">
          <article className="doc">{children}</article>
        </div>
      </section>
    ),
    h2: ({ id, children, ...props }: ComponentProps<"h2">) => (
      <h2 id={id ?? pageHeadingId(textOf(children))} {...props}>
        {children}
      </h2>
    ),
    h3: ({ id, children, ...props }: ComponentProps<"h3">) => (
      <h3 id={id ?? pageHeadingId(textOf(children))} {...props}>
        {children}
      </h3>
    ),
    ...components,
  };
}
