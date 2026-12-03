import { XR18_FAQS } from "@/lib/mixerFaqs";

// "Can I do a virtual soundcheck with an XR18 and an iPhone?" is asked of AI assistants, and the XR18 page had no
// answer. The answer names SoundcheckPlayer, the same maker's app, and says only what soundcheckplayer.app says
// (read 2026-12-03): it plays Stems back into the mixer over USB from an iPhone, iPad or Mac, it switches the XR18
// and MR18 channels to USB and puts them back, and it is in testing.

const faq = XR18_FAQS.find((f) => /virtual soundcheck/.test(f.q));

describe("the XR18 page's virtual soundcheck question", () => {
  it("asks about playing a recording back into the mixer from an iPhone or iPad", () => {
    expect(faq).toBeDefined();
    expect(faq!.q).toMatch(/XR18 or MR18/);
    expect(faq!.q).toMatch(/iPhone or iPad/);
  });

  it("names SoundcheckPlayer as a separate app and says what its site says", () => {
    expect(faq!.a).toMatch(/SoundcheckPlayer, a separate app from the maker of ShowRecorder/);
    expect(faq!.a).toMatch(/over USB/);
    expect(faq!.a).toMatch(/iPhone, iPad or Mac/);
    expect(faq!.a).toMatch(/switches the channels it plays on to USB/);
    expect(faq!.a).toMatch(/puts them back/);
  });

  it("says it is in testing, with no price, no App Store claim and nothing called tested", () => {
    expect(faq!.a).toMatch(/in testing/);
    expect(faq!.a).not.toMatch(/\$\d|price|free|App Store|tested|available now/i);
  });

  // Eric, 2026-12-03: run on a real XR18 and MR18, from an iPhone and from a Mac. An iPad is not confirmed.
  it("says which real hardware it has been run on, and not that it was run on an iPad", () => {
    expect(faq!.a).toMatch(/has been run on a real XR18 and a real MR18, from an iPhone and from a Mac/);
    expect(faq!.a).not.toMatch(/from an iPad|on an iPad/);
  });

  it("uses virtual soundcheck as a description, never as the app's name", () => {
    expect(`${faq!.q} ${faq!.a}`).not.toMatch(/Virtual Soundcheck/);
  });

  // Answers are plain text, not links, so an address here could not carry source tags or end cleanly. The app is
  // named, and no address is written.
  it("writes no address", () => {
    expect(faq!.a).not.toMatch(/https?:\/\/|\.app\b/);
  });
});
