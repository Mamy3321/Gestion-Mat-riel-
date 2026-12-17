import { useEffect, useState } from "react";

import { Navigate, useNavigate } from "react-router-dom";
import {
  Check,
  CheckCircle2,
  Eye,
  EyeOff,
  LockKeyhole,
  Mail,
  Moon,
  Sun,
  UserPlus,
} from "lucide-react";

import "../css/login.css";

import { useAuth } from "../auth/AuthContext";
import { apiError } from "../api/api";

export default function Login() {
  const { user, login, loading } = useAuth();
  const navigate = useNavigate();

  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);

  const [error, setError] = useState("");
  const [emailError, setEmailError] = useState("");
  const [passwordError, setPasswordError] = useState("");

  /* =====================================================
     DARK / LIGHT MODE
     ===================================================== */

  const [darkMode, setDarkMode] = useState(() => {
    return localStorage.getItem("login-theme") === "dark";
  });

  useEffect(() => {
    localStorage.setItem(
      "login-theme",
      darkMode ? "dark" : "light"
    );
  }, [darkMode]);

  if (user) {
    return <Navigate to="/dashboard" replace />;
  }

  function validateForm() {
    let valid = true;

    setEmailError("");
    setPasswordError("");
    setError("");

    const cleanEmail = email.trim();

    if (!cleanEmail) {
      setEmailError(
        "L'adresse email est obligatoire."
      );

      valid = false;
    } else if (
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(
        cleanEmail
      )
    ) {
      setEmailError(
        "Veuillez saisir une adresse email valide."
      );

      valid = false;
    }

    if (!password) {
      setPasswordError(
        "Le mot de passe est obligatoire."
      );

      valid = false;
    }

    return valid;
  }

  async function handleSubmit(
    event: React.FormEvent<HTMLFormElement>
  ) {
    event.preventDefault();

    if (!validateForm()) {
      return;
    }

    try {
      await login(
        email.trim(),
        password
      );

      navigate("/dashboard", {
        replace: true,
      });
    } catch (err) {
      setError(
        apiError(
          err,
          "Email ou mot de passe incorrect."
        )
      );
    }
  }

  function handleEmailChange(
    event: React.ChangeEvent<HTMLInputElement>
  ) {
    setEmail(event.target.value);

    if (emailError) {
      setEmailError("");
    }

    if (error) {
      setError("");
    }
  }

  function handlePasswordChange(
    event: React.ChangeEvent<HTMLInputElement>
  ) {
    setPassword(event.target.value);

    if (passwordError) {
      setPasswordError("");
    }

    if (error) {
      setError("");
    }
  }

  return (
    <main
      className={`auth-login-page ${
        darkMode ? "auth-login-dark" : "auth-login-light"
      }`}
    >
      {/* =====================================================
          THEME TOGGLE — HAUT À DROITE
          ===================================================== */}

      <button
        type="button"
        className="auth-login-theme-toggle"
        onClick={() =>
          setDarkMode((value) => !value)
        }
        aria-label={
          darkMode
            ? "Activer le mode clair"
            : "Activer le mode sombre"
        }
        title={
          darkMode
            ? "Mode clair"
            : "Mode sombre"
        }
      >
        {darkMode ? (
          <Sun size={16} strokeWidth={2} />
        ) : (
          <Moon size={16} strokeWidth={2} />
        )}
      </button>

      {/* =====================================================
          BACKGROUND DECORATION
          ===================================================== */}

      <div
        className="auth-login-background auth-login-background-top"
        aria-hidden="true"
      />

      <div
        className="auth-login-background auth-login-background-bottom"
        aria-hidden="true"
      />

      {/* =====================================================
          LEFT PANEL
          ===================================================== */}

      <section
        className="auth-login-info"
        aria-label="Présentation"
      >
        <div className="auth-login-info-decoration">
          <span />
          <span />
          <span />
        </div>

        <div className="auth-login-info-content">
          <div className="auth-login-info-title">
            <h2>
              Gardez le contrôle de
              <br />
              parc de tournage.
            </h2>

            <p>
              Suivez en temps réel chaque caméra,
              objectif et accessoire : qui l'a,
              où il est et quand il revient.
            </p>
          </div>

          <div className="auth-login-features">
            <div className="auth-login-feature">
              <span className="auth-login-feature-icon">
                <Check
                  size={15}
                  strokeWidth={2.5}
                />
              </span>

              <span>
                Disponibilité du matériel en temps réel
              </span>
            </div>

            <div className="auth-login-feature">
              <span className="auth-login-feature-icon">
                <Check
                  size={15}
                  strokeWidth={2.5}
                />
              </span>

              <span>
                Sorties et retours par scan de QR code
              </span>
            </div>

            <div className="auth-login-feature">
              <span className="auth-login-feature-icon">
                <Check
                  size={15}
                  strokeWidth={2.5}
                />
              </span>

              <span>
                Alertes de retard et de maintenance
              </span>
            </div>
          </div>
        </div>
      </section>

      {/* =====================================================
          RIGHT LOGIN AREA
          ===================================================== */}

      <section className="auth-login-content">
        <div
          className="auth-login-card"
          aria-labelledby="auth-login-title"
        >
          {/* =================================================
              BRAND
              ================================================= */}

          <div className="auth-login-brand">
            <div className="auth-login-brand-text">
              <span className="auth-login-brand-name">
                Gestion de Matériel audiovisuel
              </span>

              <span
                className="auth-login-brand-caption"
                style={{ textAlign: "center" }}
              >
                Gestion professionnelle du parc
              </span>
            </div>
          </div>

          {/* =================================================
              FORM
              ================================================= */}

          <form
            className="auth-login-form"
            onSubmit={handleSubmit}
            noValidate
          >
            {/* EMAIL */}

            <div className="auth-login-group">
              <label
                className="auth-login-label"
                htmlFor="login-email"
              >
                Adresse e-mail
              </label>

              <div
                className={`auth-login-input-wrapper ${
                  emailError
                    ? "auth-login-input-wrapper-error"
                    : ""
                }`}
              >
                <Mail
                  className="auth-login-input-icon"
                  size={17}
                  strokeWidth={1.8}
                />

                <input
                  id="login-email"
                  className={`auth-login-input ${
                    emailError
                      ? "auth-login-input-error"
                      : ""
                  }`}
                  type="email"
                  value={email}
                  onChange={handleEmailChange}
                  placeholder="votre@email.com"
                  autoComplete="email"
                  autoFocus
                  aria-invalid={Boolean(
                    emailError
                  )}
                  aria-describedby={
                    emailError
                      ? "login-email-error"
                      : undefined
                  }
                />
              </div>

              {emailError && (
                <span
                  id="login-email-error"
                  className="auth-login-field-error"
                >
                  {emailError}
                </span>
              )}
            </div>

            {/* PASSWORD */}

            <div className="auth-login-group">
              <label
                className="auth-login-label"
                htmlFor="login-password"
              >
                Mot de passe
              </label>

              <div
                className={`auth-login-input-wrapper ${
                  passwordError
                    ? "auth-login-input-wrapper-error"
                    : ""
                }`}
              >
                <LockKeyhole
                  className="auth-login-input-icon"
                  size={17}
                  strokeWidth={1.8}
                />

                <input
                  id="login-password"
                  className={`auth-login-input auth-login-password-input ${
                    passwordError
                      ? "auth-login-input-error"
                      : ""
                  }`}
                  type={
                    showPassword
                      ? "text"
                      : "password"
                  }
                  value={password}
                  onChange={handlePasswordChange}
                  placeholder="Votre mot de passe"
                  autoComplete="current-password"
                  aria-invalid={Boolean(
                    passwordError
                  )}
                  aria-describedby={
                    passwordError
                      ? "login-password-error"
                      : undefined
                  }
                />

                <button
                  type="button"
                  className="auth-login-eye"
                  onClick={() =>
                    setShowPassword(
                      (value) => !value
                    )
                  }
                  aria-label={
                    showPassword
                      ? "Masquer le mot de passe"
                      : "Afficher le mot de passe"
                  }
                  title={
                    showPassword
                      ? "Masquer le mot de passe"
                      : "Afficher le mot de passe"
                  }
                >
                  {showPassword ? (
                    <EyeOff size={17} />
                  ) : (
                    <Eye size={17} />
                  )}
                </button>
              </div>

              {passwordError && (
                <span
                  id="login-password-error"
                  className="auth-login-field-error"
                >
                  {passwordError}
                </span>
              )}
            </div>

            {/* SERVER ERROR */}

            {error && (
              <div
                className="auth-login-error"
                role="alert"
              >
                <div className="auth-login-error-icon">
                  !
                </div>

                <div className="auth-login-error-content">
                  <strong>
                    Connexion impossible
                  </strong>

                  <span>
                    {error}
                  </span>
                </div>
              </div>
            )}

            {/* SUBMIT */}

            <button
              type="submit"
              className="auth-login-submit"
              disabled={loading}
            >
              {loading ? (
                <>
                  <span className="auth-login-spinner" />

                  <span>
                    Connexion en cours...
                  </span>
                </>
              ) : (
                <>
                  <LockKeyhole
                    size={17}
                    strokeWidth={2}
                  />

                  <span>
                    Se connecter
                  </span>
                </>
              )}
            </button>
          </form>

          {/* =================================================
              SECURITY
              ================================================= */}

          <div className="auth-login-security">
            <CheckCircle2
              size={14}
              strokeWidth={2}
            />

            <span>
              Votre connexion est sécurisée.
            </span>
          </div>

          {/* =================================================
              DIVIDER
              ================================================= */}

          <div className="auth-login-divider">
            <span />
            <strong>ou</strong>
            <span />
          </div>

          {/* =================================================
              REGISTER
              ================================================= */}

          <button
            type="button"
            className="auth-login-register"
            onClick={() => navigate("/register")}
          >
            <UserPlus
              size={17}
              strokeWidth={2}
            />

            <span>
              Créer un compte
            </span>
          </button>

          {/* =================================================
              FOOTER
              ================================================= */}

          <p className="auth-login-footer">
            © {new Date().getFullYear()} Gestion de Matériel

            <span>•</span>

            Tous droits réservés
          </p>
        </div>
      </section>
    </main>
  );
}