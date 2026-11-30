import { createContext, useContext, useEffect, useMemo, useState, type ReactNode } from "react";
import api, { endpoints } from "../api/api";
import type { User } from "../types";

interface AuthContextValue {
  user: User | null;
  loading: boolean;
  login: (email: string, password: string) => Promise<void>;
  logout: () => void;
  isAdmin: boolean;
}

const AuthContext = createContext<AuthContextValue | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [user, setUser] = useState<User | null>(() => {
    const saved = localStorage.getItem("user");
    return saved ? JSON.parse(saved) : null;
  });
  const [loading, setLoading] = useState(false);

  async function login(email: string, password: string) {
    setLoading(true);
    try {
      const response = await api.post(endpoints.login, { email, password });
      const data = response.data;
      const access = data.access || data.token;
      if (!access) throw new Error("Token JWT absent dans la réponse.");
      localStorage.setItem("access_token", access);
      if (data.refresh) localStorage.setItem("refresh_token", data.refresh);

      const currentUser =
        data.user ||
        data.utilisateur ||
        {
          id: data.user_id,
          email: data.email || email,
          username: data.username,
          role: data.role || "utilisateur"
        };

      localStorage.setItem("user", JSON.stringify(currentUser));
      setUser(currentUser);
    } finally {
      setLoading(false);
    }
  }

  function logout() {
    localStorage.removeItem("access_token");
    localStorage.removeItem("refresh_token");
    localStorage.removeItem("user");
    setUser(null);
  }

  const value = useMemo(() => ({
    user,
    loading,
    login,
    logout,
    isAdmin: user?.role === "admin"
  }), [user, loading]);

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth() {
  const value = useContext(AuthContext);
  if (!value) throw new Error("useAuth doit être utilisé dans AuthProvider.");
  return value;
}