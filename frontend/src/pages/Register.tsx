import { useState } from "react";
import { useNavigate } from "react-router-dom";
import {
  Check,
  CheckCircle2,
  Eye,
  EyeOff,
  LockKeyhole,
  Mail,
  User,
  UserPlus,
  Users,
} from "lucide-react";

import "../css/register.css";

import api, {
  apiError,
  endpoints,
} from "../api/api";

type RegisterFormErrors = {
  first_name?: string;
  last_name?: string;
  email?: string;
  role?: string;
  password?: string;
  password_confirmation?: string;
};

export default function Register() {
  const navigate = useNavigate();

  const [form, setForm] = useState({
    first_name: "",
    last_name: "",
    email: "",
    role: "utilisateur",
    password: "",
    password_confirmation: "",
  });

  const [formErrors, setFormErrors] =
    useState<RegisterFormErrors>({});

  const [showPassword, setShowPassword] =
    useState(false);

  const [showConfirmation, setShowConfirmation] =
    useState(false);

  const [error, setError] = useState("");
  const [success, setSuccess] = useState(false);
  const [loading, setLoading] = useState(false);

  function handleChange(
    event:
      | React.ChangeEvent<HTMLInputElement>
      | React.ChangeEvent<HTMLSelectElement>
  ) {
    const { name, value } = event.target;

    setForm((previous) => ({
      ...previous,
      [name]: value,
    }));

    setFormErrors((previous) => ({
      ...previous,
      [name]: undefined,
    }));

    if (error) {
      setError("");
    }
  }

  function validateForm() {
    const errors: RegisterFormErrors = {};

    const firstName = form.first_name.trim();
    const lastName = form.last_name.trim();
    const email = form.email.trim();

    if (!firstName) {
      errors.first_name =
        "Le prénom est obligatoire.";
    }

    if (!lastName) {
      errors.last_name =
        "Le nom est obligatoire.";
    }

    if (!email) {
      errors.email =
        "L'adresse email est obligatoire.";
    } else if (
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)
    ) {
      errors.email =
        "Veuillez saisir une adresse email valide.";
    }

    if (!form.role) {
      errors.role =
        "Veuillez sélectionner un type de compte.";
    }

    if (!form.password) {
      errors.password =
        "Le mot de passe est obligatoire.";
    } else if (form.password.length < 8) {
      errors.password =
        "Le mot de passe doit contenir au moins 8 caractères.";
    }

    if (!form.password_confirmation) {
      errors.password_confirmation =
        "La confirmation du mot de passe est obligatoire.";
    } else if (
      form.password !==
      form.password_confirmation
    ) {
      errors.password_confirmation =
        "Les mots de passe ne correspondent pas.";
    }

    setFormErrors(errors);

    return Object.keys(errors).length === 0;
  }

  function getPasswordStrength() {
    const password = form.password;

    if (!password) {
      return 0;
    }

    let score = 0;

    if (password.length >= 8) {
      score++;
    }

    if (/[a-z]/.test(password)) {
      score++;
    }

    if (/[A-Z]/.test(password)) {
      score++;
    }

    if (/[0-9]/.test(password)) {
      score++;
    }

    if (/[^A-Za-z0-9]/.test(password)) {
      score++;
    }

    return Math.min(score, 4);
  }

  const passwordStrength =
    getPasswordStrength();

  function getPasswordStrengthLabel() {
    if (!form.password) {
      return "";
    }

    if (passwordStrength <= 1) {
      return "Faible";
    }

    if (passwordStrength === 2) {
      return "Moyen";
    }

    if (passwordStrength === 3) {
      return "Bon";
    }

    return "Fort";
  }

  async function handleSubmit(
    event: React.FormEvent<HTMLFormElement>
  ) {
    event.preventDefault();

    setError("");
    setSuccess(false);

    if (!validateForm()) {
      return;
    }

    setLoading(true);

    try {
      await api.post(
        endpoints.register,
        {
          first_name:
            form.first_name.trim(),

          last_name:
            form.last_name.trim(),

          email:
            form.email.trim(),

          role: form.role,

          password:
            form.password,

          password_confirmation:
            form.password_confirmation,
        }
      );

      /*
       * =====================================================
       * COMPTE CRÉÉ AVEC SUCCÈS
       * =====================================================
       *
       * La notification reste visible sur Register
       * pendant 3 secondes.
       *
       * Ensuite, on redirige vers Login avec le message
       * transmis dans le state React Router.
       */

      setSuccess(true);

      setForm({
        first_name: "",
        last_name: "",
        email: "",
        role: "utilisateur",
        password: "",
        password_confirmation: "",
      });

      setFormErrors({});

      window.setTimeout(() => {
        navigate("/login", {
          replace: true,
          state: {
            successMessage:
              "Votre compte a été créé avec succès. Il est en attente de validation par un administrateur.",
          },
        });
      }, 3000);
    } catch (err) {
      setError(
        apiError(
          err,
          "Impossible de créer le compte."
        )
      );
    } finally {
      setLoading(false);
    }
  }

  return (
    <main className="auth-register-page">
      {/* =====================================================
          LEFT PANEL
          ===================================================== */}

      <section
        className="auth-register-info"
        aria-label="Présentation"
      >
        <div className="auth-register-info-decoration">
          <span />
          <span />
          <span />
        </div>

        <div className="auth-register-info-content">
          <div className="auth-register-info-title">
            <h2>
              Gardez le contrôle de
              <br />
              votre parc de tournage.
            </h2>

            <p>
              Suivez en temps réel chaque caméra,
              objectif et accessoire : qui l'a,
              où il est et quand il revient.
            </p>
          </div>

          <div className="auth-register-features">
            <div className="auth-register-feature">
              <span className="auth-register-feature-icon">
                <Check
                  size={15}
                  strokeWidth={2.5}
                />
              </span>

              <span>
                Disponibilité du matériel en temps réel
              </span>
            </div>

            <div className="auth-register-feature">
              <span className="auth-register-feature-icon">
                <Check
                  size={15}
                  strokeWidth={2.5}
                />
              </span>

              <span>
                Sorties et retours par scan de QR code
              </span>
            </div>

            <div className="auth-register-feature">
              <span className="auth-register-feature-icon">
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
          RIGHT PANEL
          ===================================================== */}

      <section className="auth-register-content">
        <div
          className="auth-register-card"
          aria-labelledby="auth-register-title"
        >
          {/* =================================================
              HEADER
              ================================================= */}

          <header className="auth-register-header">
            <h1
              id="auth-register-title"
              className="auth-register-title"
            >
              Créer un compte
            </h1>

            <p className="auth-register-subtitle">
              Créez votre compte pour accéder à
              votre espace de gestion.
            </p>
          </header>

          {/* =================================================
              SUCCESS
              ================================================= */}

          {success && (
            <div
              className="auth-register-success"
              role="status"
              aria-live="polite"
            >
              <CheckCircle2
                size={18}
                strokeWidth={2.2}
              />

              <div>
                <strong>
                  Compte créé avec succès !
                </strong>

                <span>
                  Votre compte est en attente de
                  validation par un administrateur.
                </span>
              </div>
            </div>
          )}

          {/* =================================================
              FORM
              ================================================= */}

          <form
            className="auth-register-form"
            onSubmit={handleSubmit}
            noValidate
          >
            {/* PRÉNOM + NOM */}

            <div className="auth-register-row">
              <div className="auth-register-group">
                <label
                  className="auth-register-label"
                  htmlFor="register-first-name"
                >
                  Prénom
                </label>

                <div
                  className={`auth-register-input-wrapper ${
                    formErrors.first_name
                      ? "auth-register-input-wrapper-error"
                      : ""
                  }`}
                >
                  <User
                    className="auth-register-input-icon"
                    size={17}
                    strokeWidth={1.8}
                  />

                  <input
                    id="register-first-name"
                    className={`auth-register-input ${
                      formErrors.first_name
                        ? "auth-register-input-error"
                        : ""
                    }`}
                    name="first_name"
                    type="text"
                    value={form.first_name}
                    onChange={handleChange}
                    placeholder="Votre prénom"
                    autoComplete="given-name"
                    autoFocus
                    aria-invalid={Boolean(
                      formErrors.first_name
                    )}
                    aria-describedby={
                      formErrors.first_name
                        ? "register-first-name-error"
                        : undefined
                    }
                  />
                </div>

                {formErrors.first_name && (
                  <span
                    id="register-first-name-error"
                    className="auth-register-field-error"
                  >
                    {formErrors.first_name}
                  </span>
                )}
              </div>

              <div className="auth-register-group">
                <label
                  className="auth-register-label"
                  htmlFor="register-last-name"
                >
                  Nom
                </label>

                <div
                  className={`auth-register-input-wrapper ${
                    formErrors.last_name
                      ? "auth-register-input-wrapper-error"
                      : ""
                  }`}
                >
                  <User
                    className="auth-register-input-icon"
                    size={17}
                    strokeWidth={1.8}
                  />

                  <input
                    id="register-last-name"
                    className={`auth-register-input ${
                      formErrors.last_name
                        ? "auth-register-input-error"
                        : ""
                    }`}
                    name="last_name"
                    type="text"
                    value={form.last_name}
                    onChange={handleChange}
                    placeholder="Votre nom"
                    autoComplete="family-name"
                    aria-invalid={Boolean(
                      formErrors.last_name
                    )}
                    aria-describedby={
                      formErrors.last_name
                        ? "register-last-name-error"
                        : undefined
                    }
                  />
                </div>

                {formErrors.last_name && (
                  <span
                    id="register-last-name-error"
                    className="auth-register-field-error"
                  >
                    {formErrors.last_name}
                  </span>
                )}
              </div>
            </div>

            {/* EMAIL */}

            <div className="auth-register-group">
              <label
                className="auth-register-label"
                htmlFor="register-email"
              >
                Adresse e-mail
              </label>

              <div
                className={`auth-register-input-wrapper ${
                  formErrors.email
                    ? "auth-register-input-wrapper-error"
                    : ""
                }`}
              >
                <Mail
                  className="auth-register-input-icon"
                  size={17}
                  strokeWidth={1.8}
                />

                <input
                  id="register-email"
                  className={`auth-register-input ${
                    formErrors.email
                      ? "auth-register-input-error"
                      : ""
                  }`}
                  name="email"
                  type="email"
                  value={form.email}
                  onChange={handleChange}
                  placeholder="votre@email.com"
                  autoComplete="email"
                  aria-invalid={Boolean(
                    formErrors.email
                  )}
                  aria-describedby={
                    formErrors.email
                      ? "register-email-error"
                      : undefined
                  }
                />
              </div>

              {formErrors.email && (
                <span
                  id="register-email-error"
                  className="auth-register-field-error"
                >
                  {formErrors.email}
                </span>
              )}
            </div>

            {/* RÔLE */}

            <div className="auth-register-group">
              <label
                className="auth-register-label"
                htmlFor="register-role"
              >
                Type de compte
              </label>

              <div
                className={`auth-register-input-wrapper ${
                  formErrors.role
                    ? "auth-register-input-wrapper-error"
                    : ""
                }`}
              >
                <Users
                  className="auth-register-input-icon"
                  size={17}
                  strokeWidth={1.8}
                />

                <select
                  id="register-role"
                  className={`auth-register-input auth-register-select ${
                    formErrors.role
                      ? "auth-register-input-error"
                      : ""
                  }`}
                  name="role"
                  value={form.role}
                  onChange={handleChange}
                  aria-invalid={Boolean(
                    formErrors.role
                  )}
                  aria-describedby={
                    formErrors.role
                      ? "register-role-error"
                      : undefined
                  }
                >
                  <option value="utilisateur">
                    Utilisateur simple
                  </option>

                  <option value="equipe">
                    Équipe
                  </option>
                </select>
              </div>

              {formErrors.role && (
                <span
                  id="register-role-error"
                  className="auth-register-field-error"
                >
                  {formErrors.role}
                </span>
              )}
            </div>

            {/* PASSWORD */}

            <div className="auth-register-group">
              <label
                className="auth-register-label"
                htmlFor="register-password"
              >
                Mot de passe
              </label>

              <div
                className={`auth-register-input-wrapper ${
                  formErrors.password
                    ? "auth-register-input-wrapper-error"
                    : ""
                }`}
              >
                <LockKeyhole
                  className="auth-register-input-icon"
                  size={17}
                  strokeWidth={1.8}
                />

                <input
                  id="register-password"
                  className={`auth-register-input auth-register-password-input ${
                    formErrors.password
                      ? "auth-register-input-error"
                      : ""
                  }`}
                  name="password"
                  type={
                    showPassword
                      ? "text"
                      : "password"
                  }
                  value={form.password}
                  onChange={handleChange}
                  placeholder="Minimum 8 caractères"
                  autoComplete="new-password"
                  aria-invalid={Boolean(
                    formErrors.password
                  )}
                  aria-describedby={
                    formErrors.password
                      ? "register-password-error"
                      : "register-password-help"
                  }
                />

                <button
                  type="button"
                  className="auth-register-eye"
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

              {/* PASSWORD STRENGTH */}

              {form.password && (
                <div className="auth-register-password-strength">
                  <div className="auth-register-strength-bars">
                    {[1, 2, 3, 4].map(
                      (level) => (
                        <span
                          key={level}
                          className={
                            level <=
                            passwordStrength
                              ? "is-active"
                              : ""
                          }
                        />
                      )
                    )}
                  </div>

                  <span
                    className={
                      passwordStrength >= 3
                        ? "is-good"
                        : ""
                    }
                  >
                    {getPasswordStrengthLabel()}
                  </span>
                </div>
              )}

              {!formErrors.password &&
                form.password && (
                  <span
                    id="register-password-help"
                    className="auth-register-help"
                  >
                    Utilisez au moins 8 caractères
                    avec des lettres et des chiffres.
                  </span>
                )}

              {formErrors.password && (
                <span
                  id="register-password-error"
                  className="auth-register-field-error"
                >
                  {formErrors.password}
                </span>
              )}
            </div>

            {/* CONFIRMATION */}

            <div className="auth-register-group">
              <label
                className="auth-register-label"
                htmlFor="register-confirmation"
              >
                Confirmer le mot de passe
              </label>

              <div
                className={`auth-register-input-wrapper ${
                  formErrors.password_confirmation
                    ? "auth-register-input-wrapper-error"
                    : ""
                }`}
              >
                <LockKeyhole
                  className="auth-register-input-icon"
                  size={17}
                  strokeWidth={1.8}
                />

                <input
                  id="register-confirmation"
                  className={`auth-register-input auth-register-password-input ${
                    formErrors.password_confirmation
                      ? "auth-register-input-error"
                      : ""
                  }`}
                  name="password_confirmation"
                  type={
                    showConfirmation
                      ? "text"
                      : "password"
                  }
                  value={
                    form.password_confirmation
                  }
                  onChange={handleChange}
                  placeholder="Retapez votre mot de passe"
                  autoComplete="new-password"
                  aria-invalid={Boolean(
                    formErrors.password_confirmation
                  )}
                  aria-describedby={
                    formErrors.password_confirmation
                      ? "register-confirmation-error"
                      : undefined
                  }
                />

                <button
                  type="button"
                  className="auth-register-eye"
                  onClick={() =>
                    setShowConfirmation(
                      (value) => !value
                    )
                  }
                  aria-label={
                    showConfirmation
                      ? "Masquer le mot de passe"
                      : "Afficher le mot de passe"
                  }
                  title={
                    showConfirmation
                      ? "Masquer le mot de passe"
                      : "Afficher le mot de passe"
                  }
                >
                  {showConfirmation ? (
                    <EyeOff size={17} />
                  ) : (
                    <Eye size={17} />
                  )}
                </button>
              </div>

              {formErrors.password_confirmation && (
                <span
                  id="register-confirmation-error"
                  className="auth-register-field-error"
                >
                  {
                    formErrors.password_confirmation
                  }
                </span>
              )}
            </div>

            {/* SERVER ERROR */}

            {error && (
              <div
                className="auth-register-error"
                role="alert"
              >
                <div className="auth-register-error-icon">
                  !
                </div>

                <div className="auth-register-error-content">
                  <strong>
                    Création du compte impossible
                  </strong>

                  <span>{error}</span>
                </div>
              </div>
            )}

            {/* SUBMIT */}

            <button
              type="submit"
              className="auth-register-submit"
              disabled={loading || success}
            >
              {loading ? (
                <>
                  <span className="auth-register-spinner" />

                  <span>
                    Création du compte...
                  </span>
                </>
              ) : (
                <>
                  <UserPlus
                    size={17}
                    strokeWidth={2}
                  />

                  <span>
                    Créer mon compte
                  </span>
                </>
              )}
            </button>
          </form>

          {/* =================================================
              SECURITY
              ================================================= */}

          <div className="auth-register-security">
            <CheckCircle2
              size={14}
              strokeWidth={2}
            />

            <span>
              Votre compte devra être validé par un
              administrateur avant votre première
              connexion.
            </span>
          </div>

          {/* =================================================
              LOGIN LINK
              ================================================= */}

          <p className="auth-register-login-link">
            Déjà un compte ?
            <button
              type="button"
              onClick={() => navigate("/login")}
            >
              Se connecter
            </button>
          </p>

          {/* =================================================
              FOOTER
              ================================================= */}

          <p className="auth-register-footer">
            © {new Date().getFullYear()} Gestion de Matériel
            <span>•</span>
            Tous droits réservés
          </p>
        </div>
      </section>
    </main>
  );
}