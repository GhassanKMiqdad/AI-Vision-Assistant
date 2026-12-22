import { render, type RenderOptions } from "@testing-library/react";
import type { ReactElement, ReactNode } from "react";
import { I18nProvider } from "@/i18n/I18nProvider";
import type { Locale } from "@/i18n/config";
import { NotifierProvider } from "@/components/providers/Notifier";

export function renderWithLocale(ui: ReactElement, locale: Locale = "en", options?: RenderOptions) {
  const Wrapper = ({ children }: { children: ReactNode }) => (
    <I18nProvider locale={locale}>
      <NotifierProvider>{children}</NotifierProvider>
    </I18nProvider>
  );
  return render(ui, { wrapper: Wrapper, ...options });
}
