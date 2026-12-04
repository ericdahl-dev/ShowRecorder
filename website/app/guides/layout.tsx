import { SitePage } from "@/components/SitePage";

// Every guide (the hub, the mixer guides, the tap-point guide, the best-app guide and the no-laptop guide) in the
// running-text frame. Each guide has its own App Store slot with its own campaign; the close is the footer's default.
export default function GuidesLayout({ children }: { children: React.ReactNode }) {
  return <SitePage doc>{children}</SitePage>;
}
