import { SitePage } from "@/components/SitePage";

// The support page in the running-text frame, with the footer's default close.
export default function SupportLayout({ children }: { children: React.ReactNode }) {
  return <SitePage doc>{children}</SitePage>;
}
