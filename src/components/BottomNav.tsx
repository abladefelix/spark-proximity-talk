import { Link } from "@tanstack/react-router";
import { Radar, MessagesSquare, UserRound, Sparkles } from "lucide-react";

import { GoProButton } from "@/components/GoProButton";
import { useChatNotificationsCount } from "@/hooks/useChatNotificationsCount";
import { useLocalNotificationsCount } from "@/hooks/useLocalNotifications";
import { useRadarNotificationsCount } from "@/hooks/useRadarNotificationsCount";
import { useKeyboardOpen } from "@/hooks/useKeyboardInset";

const items = [
  { to: "/radar", label: "Radar", icon: Radar },
  { to: "/local", label: "Local", icon: Sparkles },
  { to: "/chats", label: "Chats", icon: MessagesSquare },
  { to: "/profile", label: "You", icon: UserRound },
] as const;

export function BottomNav() {
  const { count: localCount } = useLocalNotificationsCount();
  const { count: chatCount } = useChatNotificationsCount();
  const { count: radarCount } = useRadarNotificationsCount();
  const keyboardOpen = useKeyboardOpen();

  return (
    <nav
      aria-label="Main navigation"
      aria-hidden={keyboardOpen || undefined}
      className={`glass-bottom-nav ${keyboardOpen ? "hidden" : ""}`}
    >

      <div className="glass-nav-surface">
        {items.map(({ to, label, icon: Icon }) => {
          const badgeCount =
            to === "/local"
              ? localCount
              : to === "/chats"
                ? chatCount
                : to === "/radar"
                  ? radarCount
                  : 0;

          return (
            <Link
              key={to}
              to={to}
              className="glass-nav-tab"
              activeProps={{ className: "glass-nav-tab-active" }}
            >
              <span className="relative">
                <Icon className="size-[22px] shrink-0" />
                {badgeCount > 0 && (
                  <span className="absolute -right-1.5 -top-1 flex h-4 min-w-[16px] items-center justify-center rounded-full bg-primary px-1 text-[9px] font-semibold text-primary-foreground">
                    {badgeCount > 99 ? "99+" : badgeCount}
                  </span>
                )}
              </span>
              <span className="max-w-full truncate">{label}</span>
            </Link>
          );
        })}
        <GoProButton variant="nav" />
      </div>
    </nav>
  );
}


