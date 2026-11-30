import axios from "axios";

export const API_BASE =
  import.meta.env.VITE_API_URL?.replace(/\/+$/, "") ||
  "http://127.0.0.1:8001/api";

export const API_ORIGIN = API_BASE.replace(/\/api\/?$/, "");

export const api = axios.create({
  baseURL: API_BASE,
});

api.interceptors.request.use((config) => {
  const token = localStorage.getItem("access_token");

  if (token) {
    config.headers.Authorization = `Bearer ${token}`;
  }

  if (config.data instanceof FormData) {
    delete config.headers["Content-Type"];
  } else {
    config.headers["Content-Type"] = "application/json";
  }

  return config;
});

api.interceptors.response.use(
  (response) => response,
  (error) => {
    if (error.response?.status === 401) {
      localStorage.removeItem("access_token");
      localStorage.removeItem("refresh_token");
    }

    return Promise.reject(error);
  },
);

export const endpoints = {
  login: "/auth/login/",
  register: "/auth/register/",
  dashboard: "/dashboard/",
  users: "/users/",
  categories: "/categories/",
  materials: "/materiels/",
  projects: "/projets/",
  loans: "/emprunts/",
  notifications: "/notifications/",
};

// Normalisation des listes paginées ou non paginées
export function listData<T>(data: unknown): T[] {
  if (Array.isArray(data)) {
    return data as T[];
  }

  if (
    data &&
    typeof data === "object" &&
    "results" in data
  ) {
    const results = (
      data as { results?: unknown }
    ).results;

    return Array.isArray(results)
      ? (results as T[])
      : [];
  }

  return [];
}

// Gestion des messages d'erreur API
export function apiError(
  error: unknown,
  fallback = "Une erreur est survenue.",
): string {
  if (axios.isAxiosError(error)) {
    const data = error.response?.data;

    if (typeof data === "string") {
      return data;
    }

    if (
      data &&
      typeof data === "object" &&
      "detail" in data
    ) {
      return String(
        (data as { detail?: unknown }).detail,
      );
    }

    if (
      data &&
      typeof data === "object" &&
      "message" in data
    ) {
      return String(
        (data as { message?: unknown }).message,
      );
    }

    if (
      data &&
      typeof data === "object"
    ) {
      const messages: string[] = [];

      Object.entries(data).forEach(
        ([field, value]) => {
          if (Array.isArray(value)) {
            messages.push(
              `${field}: ${value.join(", ")}`,
            );
          } else if (value) {
            messages.push(
              `${field}: ${String(value)}`,
            );
          }
        },
      );

      if (messages.length > 0) {
        return messages.join(" | ");
      }
    }
  }

  if (error instanceof Error) {
    return error.message;
  }

  return fallback;
}

export default api;