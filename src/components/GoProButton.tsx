import { useRef, useState } from "react";
import { Crown } from "lucide-react";

import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
  DialogTrigger,
} from "@/components/ui/dialog";
import { ProUpgradeCard } from "@/components/ProUpgradeCard";
import { useBillingInfo, useMySubscription } from "@/hooks/useBilling";
import { cn } from "@/lib/utils";

type Props = {
  /** "icon" small round, "full" wide button, "nav" bottom-bar tab. */
  variant?: "icon" | "full" | "nav";
  className?: string;
};

/** Opens the membership sheet so anyone can go Pro after signing up. */
export function GoProButton({ variant = "icon", className }: Props) {
  const { data: billing, isLoading, isError, refetch } = useBillingInfo();
  const { data: sub } = useMySubscription();
  const [open, setOpen] = useState(false);
  const openedFromPointer = useRef(false);

  // Keep the navigation slot stable while auth restores on a cold launch. If
  // settings fail once, leave a visible retry control instead of making the
  // subscription entry disappear completely.
  if (isLoading && variant !== "nav") {
    return <div aria-hidden className={cn("size-9", className)} />;
  }

  if (isError && !billing && variant !== "nav") {
    return (
      <Button
        type="button"
        variant="ghost"
        size={variant === "full" ? "default" : "icon"}
        aria-label="Reload Pro membership"
        className={cn(
          variant === "full" ? "w-full" : "size-9 rounded-full",
          className,
        )}
        onClick={() => void refetch()}
      >
        <Crown className="size-5 shrink-0" />
        {variant === "full" ? <span className="ml-2">Reload membership</span> : null}
      </Button>
    );
  }

  if (!billing?.enabled && variant !== "nav" && !sub?.isPro) return null;

  const isPro = Boolean(sub?.isPro);
  const membershipLabel = billing?.pro_label || "SKANAROUND Pro";

  return (
    <Dialog open={open} onOpenChange={setOpen}>
      <DialogTrigger asChild>
        {variant === "nav" ? (
          <button
            type="button"
            aria-label={isPro ? membershipLabel : "Go Pro"}
            className={cn(
              "glass-nav-tab glass-nav-tab-pro",
              className,
            )}
            onPointerDown={() => {
              openedFromPointer.current = true;
            }}
            onKeyDown={() => {
              openedFromPointer.current = false;
            }}
          >
            <Crown className={cn("size-[22px] shrink-0", open && "fill-current")} />
            <span className="max-w-full truncate">Pro</span>
          </button>
        ) : variant === "icon" ? (
          <button
            type="button"
            aria-label={isPro ? membershipLabel : "Go Pro"}
            className={cn(
              "flex size-9 items-center justify-center rounded-full border border-primary/40 bg-primary/10 text-primary transition-colors hover:bg-primary/20",
              className,
            )}
          >
            <Crown className={cn("size-4", isPro && "fill-current")} />
          </button>
        ) : (
          <Button
            variant={isPro ? "outline" : "heat"}
            size="lg"
            className={cn("w-full", className)}
          >
            <Crown className={cn("mr-2 size-4", isPro && "fill-current")} />
            {isPro ? `You're on ${membershipLabel}` : "Go Pro"}
          </Button>
        )}
      </DialogTrigger>

      <DialogContent
        onCloseAutoFocus={(event) => {
          // Touch/mouse dismissal should not leave a focus highlight on the tab.
          // Preserve normal focus restoration for keyboard users.
          if (variant === "nav" && openedFromPointer.current) event.preventDefault();
          openedFromPointer.current = false;
        }}
        className="flex max-h-[calc(100dvh-var(--safe-top)-var(--safe-bottom)-1rem)] w-[calc(100vw-1rem)] max-w-md flex-col gap-0 overflow-hidden rounded-2xl p-0"
      >
        <DialogHeader className="shrink-0 border-b border-border px-5 pb-4 pt-5 pr-12 text-left">
          <DialogTitle>{membershipLabel}</DialogTitle>
          <DialogDescription>{billing?.pro_pitch || "Your membership and Pro benefits."}</DialogDescription>
        </DialogHeader>
        <div
          data-scrollable
          className="min-h-0 flex-1 overflow-y-auto px-4 py-4 pb-[max(1rem,var(--safe-bottom))]"
        >
          <ProUpgradeCard />
        </div>
      </DialogContent>
    </Dialog>
  );
}
