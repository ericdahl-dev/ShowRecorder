import { Fragment } from "react";
import { priceSegments } from "@/lib/price";

// A line of copy that states Pro's price. Each price in it is written twice, the launch wording and the wording from
// the cutoff on; app/globals.css shows one by the class the head script puts on <html> (lib/price.ts). Both are in the
// static HTML, so the right one is in the first paint and React never changes the text.
export function PriceText({ text }: { text: string }) {
  return (
    <>
      {priceSegments(text).map((s, i) =>
        typeof s === "string" ? (
          <Fragment key={i}>{s}</Fragment>
        ) : (
          <Fragment key={i}>
            <span data-pro-price="launch">{s.launch}</span>
            <span data-pro-price="regular">{s.regular}</span>
          </Fragment>
        ),
      )}
    </>
  );
}
