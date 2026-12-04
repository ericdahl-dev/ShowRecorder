import { SitePage } from "@/components/SitePage";

// The privacy page in the running-text frame, with the footer's default close.
export default function PrivacyLayout({ children }: { children: React.ReactNode }) {
  return <SitePage doc>{children}</SitePage>;
}
