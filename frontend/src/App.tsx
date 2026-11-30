import { Navigate, Route, Routes } from "react-router-dom";
import { useAuth } from "./auth/AuthContext";

import Layout from "./components/Layout";

import Login from "./pages/Login";
import Register from "./pages/Register";
import Dashboard from "./pages/Dashboard";
import Inventory from "./pages/Materiel";
import Projects from "./pages/Projects";
import ProjectDetail from "./pages/ProjectDetail";
import Loans from "./pages/Loans";
import Notifications from "./pages/Notifications";
import Users from "./pages/Users";
import Profile from "./pages/Profile";

function Protected() {
  const { user } = useAuth();

  return user ? (
    <Layout />
  ) : (
    <Navigate to="/login" replace />
  );
}

export default function App() {
  return (
    <Routes>
      {/* =========================
          AUTH
      ========================== */}

      <Route
        path="/login"
        element={<Login />}
      />

      <Route
        path="/register"
        element={<Register />}
      />

      {/* =========================
          PAGES PROTÉGÉES
      ========================== */}

      <Route element={<Protected />}>
        <Route
          index
          element={
            <Navigate
              to="/dashboard"
              replace
            />
          }
        />

        <Route
          path="/dashboard"
          element={<Dashboard />}
        />

        <Route
          path="/materiels"
          element={<Inventory />}
        />

        <Route
          path="/projets"
          element={<Projects />}
        />

        <Route
          path="/projets/:id"
          element={<ProjectDetail />}
        />

        <Route
          path="/emprunts"
          element={<Loans />}
        />

        <Route
          path="/notifications"
          element={<Notifications />}
        />

        <Route
          path="/utilisateurs"
          element={<Users />}
        />

        <Route
          path="/profil"
          element={<Profile />}
        />
      </Route>

      {/* =========================
          ROUTE INCONNUE
      ========================== */}

      <Route
        path="*"
        element={
          <Navigate
            to="/login"
            replace
          />
        }
      />
    </Routes>
  );
}