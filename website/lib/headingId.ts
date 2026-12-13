import { Children, isValidElement, type ReactNode } from "react";

// The id an MDX heading gets (mdx-components.tsx), so a page can link to its own sections: lowercase, punctuation
// dropped, spaces to hyphens. "X32 on Mac, iPad and iPhone" -> "x32-on-mac-ipad-and-iphone".
export function headingId(text: string): string {
  return text
    .toLowerCase()
    .replace(/[^a-z0-9 -]/g, "")
    .trim()
    .replace(/ +/g, "-");
}

// Headings renamed after another page linked to them keep their old id, so those links still land. The guides hub
// links to these two (VIRTUAL_SOUNDCHECK_COPY.playback in lib/mixerGuides.ts); the other guides' renamed headings
// had no links and take the id of their new text.
export const KEPT_HEADING_IDS: Readonly<Record<string, string>> = {
  "Record for a virtual soundcheck on an XR18": "xr18-playback-for-virtual-soundcheck",
  "Record for a virtual soundcheck on an X32": "x32-playback-for-virtual-soundcheck",
};

// The id an MDX h2 or h3 gets on the page: its kept id, or the one from its text.
export const pageHeadingId = (text: string): string => KEPT_HEADING_IDS[text] ?? headingId(text);

// The plain text of a heading's children (text, or inline elements such as <code> or <strong> around text).
export function textOf(node: ReactNode): string {
  return Children.toArray(node)
    .map((c) => (typeof c === "string" || typeof c === "number" ? String(c) : isValidElement<{ children?: ReactNode }>(c) ? textOf(c.props.children) : ""))
    .join("");
}
