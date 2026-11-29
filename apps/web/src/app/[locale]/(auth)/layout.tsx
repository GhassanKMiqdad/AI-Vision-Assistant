import { AuthShell } from "@/components/auth/AuthShell";

export default function AuthLayout({ children }: LayoutProps<"/[locale]">) {
  return <AuthShell>{children}</AuthShell>;
}
