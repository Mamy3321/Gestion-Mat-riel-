import { useEffect, useState } from "react";
import { NavLink, Outlet } from "react-router-dom";
import {
  Bell,
  Box,
  CalendarDays,
  ChevronDown,
  ClipboardList,
  LayoutDashboard,
  LogOut,
  Menu,
  Moon,
  Package,
  Sun,
  UserCircle,
  Users,
  X,
} from "lucide-react";

import { useAuth } from "../auth/AuthContext";
import {
  api,
  endpoints,
  listData,
} from "../api/api";
import "../css/layout.css";

import type {
  Notification,
} from "../types";

function roleLabel(role?: string) {
  const roles: Record<string, string> = {
    admin: "Administrateur",
    equipe: "Équipe",
    utilisateur: "Utilisateur",
  };

  return roles[role || ""] || role || "Utilisateur";
}

// Construction de l'URL de la photo de profil
function getPhotoUrl(photo?: string | null) {
  if (!photo) return null;

  if (
    photo.startsWith("http://") ||
    photo.startsWith("https://")
  ) {
    return photo;
  }

  return `${
    import.meta.env.VITE_API_URL?.replace(
      /\/api\/?$/,
      "",
    ) || "http://127.0.0.1:8001"
  }${
    photo.startsWith("/")
      ? ""
      : "/"
  }${photo}`;
}

export default function Layout() {
  const {
    user,
    logout,
    isAdmin,
  } = useAuth();

  const [
    mobileMenuOpen,
    setMobileMenuOpen,
  ] = useState(false);

  const [
    showLogoutConfirm,
    setShowLogoutConfirm,
  ] = useState(false);

  const [
    notificationsCount,
    setNotificationsCount,
  ] = useState(0);

  const [
    dark,
    setDark,
  ] = useState(() => {
    const savedTheme =
      localStorage.getItem("theme");

    if (savedTheme === "dark") {
      return true;
    }

    if (savedTheme === "light") {
      return false;
    }

    return document.documentElement.classList.contains(
      "dark",
    );
  });

  /* =========================================================
     THEME
  ========================================================= */

  useEffect(() => {
    document.documentElement.classList.toggle(
      "dark",
      dark,
    );

    localStorage.setItem(
      "theme",
      dark ? "dark" : "light",
    );
  }, [dark]);

  function toggleTheme() {
    setDark((previous) => !previous);
  }

  /* =========================================================
     NOTIFICATIONS COUNT
  ========================================================= */

  async function loadNotificationsCount() {
    try {
      const response = await api.get(
        endpoints.notifications,
        {
          params: {
            cache: false,
          },
        },
      );

      const notifications =
        listData<Notification>(
          response.data,
        );

      const unreadCount =
        notifications.filter(
          (notification) =>
            notification.lu !== true,
        ).length;

      setNotificationsCount(
        unreadCount,
      );
    } catch {

    }
  }


  useEffect(() => {
    loadNotificationsCount();

    const interval =
      window.setInterval(() => {
        loadNotificationsCount();
      }, 30000);

    return () => {
      window.clearInterval(
        interval,
      );
    };
  }, []);

  useEffect(() => {
    function handleNotificationsUpdated() {
      loadNotificationsCount();
    }

    window.addEventListener(
      "notifications-updated",
      handleNotificationsUpdated,
    );

    return () => {
      window.removeEventListener(
        "notifications-updated",
        handleNotificationsUpdated,
      );
    };
  }, []);

  useEffect(() => {
    function handleVisibilityChange() {
      if (
        document.visibilityState ===
        "visible"
      ) {
        loadNotificationsCount();
      }
    }

    document.addEventListener(
      "visibilitychange",
      handleVisibilityChange,
    );

    return () => {
      document.removeEventListener(
        "visibilitychange",
        handleVisibilityChange,
      );
    };
  }, []);

  useEffect(() => {
    function handleFocus() {
      loadNotificationsCount();
    }

    window.addEventListener(
      "focus",
      handleFocus,
    );

    return () => {
      window.removeEventListener(
        "focus",
        handleFocus,
      );
    };
  }, []);

  /* =========================================================
     USER
  ========================================================= */

  const firstName =
    user?.first_name?.trim() || "";

  const lastName =
    user?.last_name?.trim() || "";

  const fullName =
    `${firstName} ${lastName}`.trim();

  const displayName =
    fullName ||
    user?.nom?.trim() ||
    user?.username?.trim() ||
    user?.email ||
    "Utilisateur";

  /* =========================================================
     INITIALS
  ========================================================= */

  const initials = fullName
    ? `${firstName.charAt(0)}${lastName.charAt(0)}`
    : displayName.charAt(0);

  /* =========================================================
     PHOTO
  ========================================================= */

  const profilePhoto =
    getPhotoUrl(user?.photo);

  /* =========================================================
     MENU
  ========================================================= */

  function closeMenu() {
    setMobileMenuOpen(false);
  }

  /* =========================================================
     LOGOUT
  ========================================================= */

  function handleLogout() {
    closeMenu();
    setShowLogoutConfirm(true);
  }

  function cancelLogout() {
    setShowLogoutConfirm(false);
  }

  function confirmLogout() {
    setShowLogoutConfirm(false);
    logout();
  }

  /* =========================================================
     NAVIGATION
  ========================================================= */

  const navigation = [
    {
      to: "/dashboard",
      label: "Tableau de bord",
      icon: LayoutDashboard,
    },
    {
      to: "/materiels",
      label: "Matériels",
      icon: Package,
    },
    {
      to: "/projets",
      label: "Projets",
      icon: CalendarDays,
    },
    {
      to: "/emprunts",
      label: "Emprunts",
      icon: ClipboardList,
    },
  ];

  if (isAdmin) {
    navigation.push({
      to: "/utilisateurs",
      label: "Utilisateurs",
      icon: Users,
    });
  }

  /* =========================================================
     RENDER
  ========================================================= */

  return (
    <div className="app-layout">

      {/* =====================================================
          SIDEBAR
      ===================================================== */}

      <aside
        className={`sidebar ${
          mobileMenuOpen
            ? "sidebar-open"
            : ""
        }`}
      >
        <div className="sidebar-brand">

          <div className="brand-icon">
            <Box size={23} />
          </div>

          <div className="brand-text">
            <strong>
              Gestion de Matériel
              <br />
              audiovisuelle
            </strong>
          </div>

          <button
            type="button"
            className="mobile-close-button"
            onClick={closeMenu}
            aria-label="Fermer le menu"
          >
            <X size={21} />
          </button>

        </div>

        {/* =================================================
            NAVIGATION
        ================================================= */}

        <nav className="sidebar-nav">

          {navigation.map((item) => {
            const Icon = item.icon;

            return (
              <NavLink
                key={item.to}
                to={item.to}
                className={({ isActive }) =>
                  `nav-link ${
                    isActive
                      ? "active"
                      : ""
                  }`
                }
                onClick={closeMenu}
              >

                <Icon size={19} />

                <span>
                  {item.label}
                </span>

              </NavLink>
            );
          })}

        </nav>

        {/* =================================================
            SIDEBAR BOTTOM
        ================================================= */}

        <div className="sidebar-bottom">

          {/* PROFIL */}

          <NavLink
            to="/profil"
            className={({ isActive }) =>
              `nav-link profile-nav-link ${
                isActive
                  ? "active"
                  : ""
              }`
            }
            onClick={closeMenu}
          >
            <UserCircle size={19} />

            <span>
              Profil
            </span>
          </NavLink>

          {/* THEME */}

          <button
            type="button"
            className="nav-link theme-link"
            onClick={toggleTheme}
          >
            {dark ? (
              <Sun size={19} />
            ) : (
              <Moon size={19} />
            )}

            <span>
              {dark
                ? "Mode clair"
                : "Mode sombre"}
            </span>
          </button>

          {/* LOGOUT */}

          <button
            type="button"
            className="nav-link danger-link"
            onClick={handleLogout}
          >
            <LogOut size={19} />

            <span>
              Déconnexion
            </span>
          </button>

        </div>
      </aside>

      {/* =====================================================
          MOBILE OVERLAY
      ===================================================== */}

      {mobileMenuOpen && (
        <div
          className="sidebar-overlay"
          onMouseDown={(event) => {
            if (
              event.target ===
              event.currentTarget
            ) {
              closeMenu();
            }
          }}
        />
      )}

      {/* =====================================================
          MAIN
      ===================================================== */}

      <main className="main-content">

        {/* ===================================================
            TOPBAR
        =================================================== */}

        <header className="topbar">

          <button
            type="button"
            className="mobile-menu-button"
            onClick={() =>
              setMobileMenuOpen(
                true,
              )
            }
            aria-label="Ouvrir le menu"
          >
            <Menu size={22} />
          </button>

          <div className="topbar-spacer" />

          <div className="topbar-actions">

            {/* =================================================
                NOTIFICATIONS
            ================================================= */}

            <NavLink
              to="/notifications"
              className="topbar-icon-button"
              aria-label="Notifications"
            >
              <Bell size={20} />

              {notificationsCount >
                0 && (
                <span className="topbar-notification-badge">
                  {notificationsCount >
                  99
                    ? "99+"
                    : notificationsCount}
                </span>
              )}
            </NavLink>

            {/* =================================================
                PROFIL
            ================================================= */}

            <NavLink
              to="/profil"
              className="user-mini"
              onClick={closeMenu}
            >

              <div className="avatar">

                <span className="avatar-fallback">
                  {initials.toUpperCase()}
                </span>

                {profilePhoto && (
                  <img
                    src={
                      profilePhoto
                    }
                    alt={
                      displayName
                    }
                    className="avatar-image"
                    onError={(
                      event,
                    ) => {
                      event.currentTarget.style.display =
                        "none";
                    }}
                  />
                )}

              </div>

              <div className="user-mini-text">

                <strong>
                  {displayName}
                </strong>

                <span>
                  {roleLabel(
                    user?.role,
                  )}
                </span>

              </div>

              <ChevronDown
                size={16}
                className="user-mini-chevron"
              />

            </NavLink>

          </div>
        </header>

        {/* ===================================================
            PAGE
        =================================================== */}

        <section className="page-content">
          <Outlet />
        </section>

      </main>

      {/* =====================================================
          LOGOUT MODAL
      ===================================================== */}

      {showLogoutConfirm && (
        <div
          className="logout-confirm-overlay"
          onMouseDown={(event) => {
            if (
              event.target ===
              event.currentTarget
            ) {
              cancelLogout();
            }
          }}
        >

          <div
            className="logout-confirm-modal"
            role="alertdialog"
            aria-modal="true"
            aria-labelledby="logout-confirm-title"
          >

            <div className="logout-confirm-icon">
              <LogOut size={24} />
            </div>

            <h3 id="logout-confirm-title">
              Déconnexion ?
            </h3>

            <p>
              Voulez-vous vraiment
              vous déconnecter ?
            </p>

            <div className="logout-confirm-actions">

              <button
                type="button"
                className="logout-confirm-cancel"
                onClick={
                  cancelLogout
                }
              >
                Annuler
              </button>

              <button
                type="button"
                className="logout-confirm-button"
                onClick={
                  confirmLogout
                }
              >
                <LogOut size={17} />
                Déconnexion
              </button>

            </div>

          </div>
        </div>
      )}

    </div>
  );
}