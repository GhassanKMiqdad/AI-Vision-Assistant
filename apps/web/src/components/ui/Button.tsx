import { forwardRef, type ButtonHTMLAttributes, type ReactNode } from "react";
import { Icon, type IconName } from "./Icon";
import styles from "./Button.module.css";

export type ButtonVariant = "primary" | "tonal" | "quiet" | "ghost" | "danger";

export interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: ButtonVariant;
  size?: "s" | "m" | "l";
  icon?: IconName;
  iconEnd?: IconName;
  busy?: boolean;
  /** Short mono index, e.g. "01", shown before the label. */
  index?: string;
  children?: ReactNode;
}

export const Button = forwardRef<HTMLButtonElement, ButtonProps>(function Button(
  { variant = "quiet", size = "m", icon, iconEnd, busy, index, className, children, type = "button", disabled, ...rest },
  ref,
) {
  return (
    <button
      ref={ref}
      type={type}
      className={[styles.button, className].filter(Boolean).join(" ")}
      data-variant={variant}
      data-size={size}
      data-busy={busy || undefined}
      aria-busy={busy || undefined}
      disabled={disabled}
      {...rest}
    >
      {index && <span className={`${styles.index} t-mono`}>{index}</span>}
      {icon && <Icon name={icon} className={styles.icon} />}
      {children !== undefined && <span className={styles.label}>{children}</span>}
      {iconEnd && <Icon name={iconEnd} className={styles.icon} />}
    </button>
  );
});
