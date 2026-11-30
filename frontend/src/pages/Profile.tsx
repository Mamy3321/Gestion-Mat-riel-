import { useEffect, useState } from "react";
import type { ChangeEvent } from "react";

import {
  Camera,
  Check,
  Eye,
  EyeOff,
  KeyRound,
  Mail,
  Shield,
  Trash2,
  UserCircle,
  X,
} from "lucide-react";

import "../css/profile.css";

import { useAuth } from "../auth/AuthContext";
import api, { apiError, API_ORIGIN } from "../api/api";
import { PageHeader } from "../components/UI";

function roleLabel(role?: string) {
  const roles: Record<string, string> = {
    admin: "Administrateur",
    equipe: "Équipe",
    utilisateur: "Utilisateur",
  };

  return roles[role || ""] || role || "Utilisateur";
}

// Construction de l'URL de la photo
function getPhotoUrl(photo?: string | null) {
  if (!photo) return null;

  if (
    photo.startsWith("http://") ||
    photo.startsWith("https://")
  ) {
    return photo;
  }

  return `${API_ORIGIN}${photo.startsWith("/") ? "" : "/"}${photo}`;
}

type ProfileFormErrors = {
  first_name?: string;
  last_name?: string;
  email?: string;
};

type PasswordFormErrors = {
  old_password?: string;
  new_password?: string;
  confirm_password?: string;
};

export default function Profile() {
  const { user } = useAuth();

  // ============================================================
  // PROFIL
  // ============================================================

  const [editing, setEditing] = useState(false);
  const [deleting, setDeleting] = useState(false);
  const [saving, setSaving] = useState(false);

  const [error, setError] = useState("");
  const [success, setSuccess] = useState("");

  const [showDeleteConfirm, setShowDeleteConfirm] =
    useState(false);

  const [photoFile, setPhotoFile] = useState<File | null>(null);
  const [photoPreview, setPhotoPreview] =
    useState<string | null>(null);

  const [form, setForm] = useState({
    first_name: "",
    last_name: "",
    email: "",
  });

  const [formErrors, setFormErrors] =
    useState<ProfileFormErrors>({});

  // ============================================================
  // MOT DE PASSE
  // ============================================================

  const [showPasswordModal, setShowPasswordModal] =
    useState(false);

  const [changingPassword, setChangingPassword] =
    useState(false);

  const [passwordForm, setPasswordForm] = useState({
    old_password: "",
    new_password: "",
    confirm_password: "",
  });

  const [passwordErrors, setPasswordErrors] =
    useState<PasswordFormErrors>({});

  const [showOldPassword, setShowOldPassword] =
    useState(false);

  const [showNewPassword, setShowNewPassword] =
    useState(false);

  const [showConfirmPassword, setShowConfirmPassword] =
    useState(false);

  // ============================================================
  // INITIALISATION DU PROFIL
  // ============================================================

  useEffect(() => {
    if (!user) return;

    setForm({
      first_name:
        user.first_name || user.prenom || "",
      last_name:
        user.last_name || user.nom || "",
      email: user.email || "",
    });

    setPhotoPreview(getPhotoUrl(user.photo));
  }, [user]);

  // ============================================================
  // NOM AFFICHÉ
  // ============================================================

  const displayName =
    user?.nom ||
    user?.last_name ||
    user?.username ||
    "Utilisateur";

  const initial =
    displayName.trim().charAt(0).toUpperCase() || "U";

  // ============================================================
  // OUVERTURE MODIFICATION PROFIL
  // ============================================================

  function openEdit() {
    setError("");
    setSuccess("");
    setPhotoFile(null);
    setFormErrors({});

    setForm({
      first_name:
        user?.first_name || user?.prenom || "",
      last_name:
        user?.last_name || user?.nom || "",
      email: user?.email || "",
    });

    setPhotoPreview(getPhotoUrl(user?.photo));
    setEditing(true);
  }

  // ============================================================
  // FERMETURE MODIFICATION PROFIL
  // ============================================================

  function closeEdit() {
    if (saving) return;

    setEditing(false);
    setPhotoFile(null);
    setPhotoPreview(getPhotoUrl(user?.photo));
    setError("");
    setFormErrors({});
  }

  // ============================================================
  // CHANGEMENT PHOTO
  // ============================================================

  function handlePhotoChange(
    event: ChangeEvent<HTMLInputElement>
  ) {
    const file = event.target.files?.[0];

    if (!file) return;

    if (!file.type.startsWith("image/")) {
      setError("Veuillez sélectionner une image.");
      event.target.value = "";
      return;
    }

    if (file.size > 5 * 1024 * 1024) {
      setError(
        "La photo ne doit pas dépasser 5 Mo."
      );
      event.target.value = "";
      return;
    }

    setError("");
    setPhotoFile(file);

    const previewUrl = URL.createObjectURL(file);
    setPhotoPreview(previewUrl);
  }

  // ============================================================
  // MODIFICATION CHAMPS PROFIL
  // ============================================================

  function updateField(
    field: "first_name" | "last_name" | "email",
    value: string
  ) {
    setForm((previous) => ({
      ...previous,
      [field]: value,
    }));

    setFormErrors((previous) => ({
      ...previous,
      [field]: undefined,
    }));

    setError("");
  }

  // ============================================================
  // VALIDATION PROFIL
  // ============================================================

  function validateProfile(): boolean {
    const firstName = form.first_name.trim();
    const lastName = form.last_name.trim();
    const email = form.email.trim();

    const errors: ProfileFormErrors = {};

    if (!firstName && !lastName) {
      errors.first_name =
        "Veuillez renseigner le prénom ou le nom.";
      errors.last_name =
        "Veuillez renseigner le prénom ou le nom.";
    }

    if (!email) {
      errors.email =
        "L'adresse email est obligatoire.";
    }

    setFormErrors(errors);

    return Object.keys(errors).length === 0;
  }

  // ============================================================
  // ENREGISTREMENT PROFIL
  // ============================================================

  async function saveProfile() {
    if (!user) return;

    if (!validateProfile()) {
      return;
    }

    const firstName = form.first_name.trim();
    const lastName = form.last_name.trim();
    const email = form.email.trim();

    setSaving(true);
    setError("");
    setSuccess("");

    try {
      const formData = new FormData();

      formData.append("first_name", firstName);
      formData.append("last_name", lastName);
      formData.append("email", email);

      if (photoFile) {
        formData.append("photo", photoFile);
      }

      const response = await api.patch(
        "/auth/profile/",
        formData
      );

      const updatedUser =
        response.data?.user || response.data;

      // Mise à jour des informations stockées localement
      let currentUser: Record<string, unknown> | null =
        null;

      try {
        currentUser = JSON.parse(
          localStorage.getItem("user") || "null"
        );
      } catch {
        currentUser = null;
      }

      const mergedUser = {
        ...(currentUser || user),
        ...(updatedUser || {}),
      };

      localStorage.setItem(
        "user",
        JSON.stringify(mergedUser)
      );

      setEditing(false);
      setPhotoFile(null);
      setFormErrors({});

      if (updatedUser?.photo) {
        setPhotoPreview(
          getPhotoUrl(updatedUser.photo)
        );
      } else {
        setPhotoPreview(
          getPhotoUrl(user.photo)
        );
      }

      setSuccess(
        "Profil modifié avec succès."
      );

      // Rechargement pour actualiser AuthContext
      window.setTimeout(() => {
        window.location.reload();
      }, 700);
    } catch (err) {
      setError(
        apiError(
          err,
          "Impossible de modifier le profil."
        )
      );
    } finally {
      setSaving(false);
    }
  }

  // ============================================================
  // OUVERTURE MOT DE PASSE
  // ============================================================

  function openPasswordModal() {
    setError("");
    setSuccess("");

    setPasswordForm({
      old_password: "",
      new_password: "",
      confirm_password: "",
    });

    setPasswordErrors({});

    setShowOldPassword(false);
    setShowNewPassword(false);
    setShowConfirmPassword(false);

    setShowPasswordModal(true);
  }

  // ============================================================
  // FERMETURE MOT DE PASSE
  // ============================================================

  function closePasswordModal() {
    if (changingPassword) return;

    setShowPasswordModal(false);

    setPasswordForm({
      old_password: "",
      new_password: "",
      confirm_password: "",
    });

    setPasswordErrors({});
    setError("");
  }

  // ============================================================
  // MODIFICATION CHAMPS MOT DE PASSE
  // ============================================================

  function updatePasswordField(
    field:
      | "old_password"
      | "new_password"
      | "confirm_password",
    value: string
  ) {
    setPasswordForm((previous) => ({
      ...previous,
      [field]: value,
    }));

    setPasswordErrors((previous) => ({
      ...previous,
      [field]: undefined,
    }));

    setError("");
  }

  // ============================================================
  // VALIDATION MOT DE PASSE
  // ============================================================

  function validatePassword(): boolean {
    const errors: PasswordFormErrors = {};

    const oldPassword =
      passwordForm.old_password.trim();

    const newPassword =
      passwordForm.new_password;

    const confirmPassword =
      passwordForm.confirm_password;

    if (!oldPassword) {
      errors.old_password =
        "L'ancien mot de passe est obligatoire.";
    }

    if (!newPassword) {
      errors.new_password =
        "Le nouveau mot de passe est obligatoire.";
    } else if (newPassword.length < 8) {
      errors.new_password =
        "Le nouveau mot de passe doit contenir au moins 8 caractères.";
    }

    if (!confirmPassword) {
      errors.confirm_password =
        "La confirmation du mot de passe est obligatoire.";
    } else if (
      newPassword &&
      newPassword !== confirmPassword
    ) {
      errors.confirm_password =
        "Les mots de passe ne correspondent pas.";
    }

    if (
      oldPassword &&
      newPassword &&
      oldPassword === newPassword
    ) {
      errors.new_password =
        "Le nouveau mot de passe doit être différent de l'ancien.";
    }

    setPasswordErrors(errors);

    return Object.keys(errors).length === 0;
  }

  // ============================================================
  // CHANGEMENT MOT DE PASSE
  // ============================================================

  async function changePassword() {
    if (!user) return;

    if (!validatePassword()) {
      return;
    }

    setChangingPassword(true);
    setError("");
    setSuccess("");

    try {
      await api.post(
        "/auth/change-password/",
        {
          old_password:
            passwordForm.old_password,
          new_password:
            passwordForm.new_password,
          confirm_password:
            passwordForm.confirm_password,
        }
      );

      setShowPasswordModal(false);

      setPasswordForm({
        old_password: "",
        new_password: "",
        confirm_password: "",
      });

      setPasswordErrors({});

      setSuccess(
        "Mot de passe modifié avec succès."
      );
    } catch (err) {
      setError(
        apiError(
          err,
          "Impossible de modifier le mot de passe."
        )
      );
    } finally {
      setChangingPassword(false);
    }
  }

  // ============================================================
  // SUPPRESSION DU COMPTE
  // ============================================================

  async function deleteAccount() {
    if (!user) return;

    setDeleting(true);
    setError("");

    try {
      await api.delete("/auth/profile/");

      localStorage.removeItem("access_token");
      localStorage.removeItem("refresh_token");
      localStorage.removeItem("user");

      window.location.href = "/login";
    } catch (err) {
      setDeleting(false);
      setShowDeleteConfirm(false);

      setError(
        apiError(
          err,
          "Impossible de supprimer le compte."
        )
      );
    }
  }

  return (
    <>
      {/* ======================================================
          HEADER
      ====================================================== */}

      <PageHeader
        title="Profil"
        subtitle="Informations de votre compte"
      />

      {/* ======================================================
          MESSAGE SUCCÈS
      ====================================================== */}

      {success && (
        <div className="profile-message profile-message-success">
          <Check size={18} />

          <span>{success}</span>

          <button
            type="button"
            onClick={() => setSuccess("")}
            aria-label="Fermer"
          >
            ×
          </button>
        </div>
      )}

      {/* ======================================================
          MESSAGE ERREUR
      ====================================================== */}

      {error && (
        <div className="profile-message profile-message-error">
          <X size={18} />

          <span>{error}</span>

          <button
            type="button"
            onClick={() => setError("")}
            aria-label="Fermer"
          >
            ×
          </button>
        </div>
      )}

      {/* ======================================================
          PROFILE CARD
      ====================================================== */}

      <div className="profile-card">
        <div className="profile-avatar-wrapper">
          <div className="profile-avatar">
            {photoPreview ? (
              <img
                src={photoPreview}
                alt="Photo de profil"
              />
            ) : (
              <>
                <span>{initial}</span>

                <UserCircle
                  className="profile-avatar-background"
                  size={90}
                />
              </>
            )}
          </div>
        </div>

        <div className="profile-main-info">
          <h2>{displayName}</h2>

          <p>
            <Mail size={16} />
            {user?.email || "—"}
          </p>

          <p>
            <Shield size={16} />
            {roleLabel(user?.role)}
          </p>
        </div>

        <UserCircle
          className="profile-bg"
          size={130}
        />
      </div>

      {/* ======================================================
          ACTIONS
      ====================================================== */}

      <div className="profile-actions">
        <button
          type="button"
          className="profile-edit-button"
          onClick={openEdit}
        >
          <UserCircle size={18} />
          Modifier le profil
        </button>

        <button
          type="button"
          className="profile-password-button"
          onClick={openPasswordModal}
        >
          <KeyRound size={18} />
          Modifier le mot de passe
        </button>

        <button
          type="button"
          className="profile-delete-button"
          onClick={() => {
            setError("");
            setShowDeleteConfirm(true);
          }}
        >
          <Trash2 size={18} />
          Supprimer le compte
        </button>
      </div>

      {/* ======================================================
          MODAL MODIFICATION PROFIL
      ====================================================== */}

      {editing && (
        <div
          className="profile-modal-overlay"
          onMouseDown={(event) => {
            if (
              event.target === event.currentTarget &&
              !saving
            ) {
              closeEdit();
            }
          }}
        >
          <div
            className="profile-modal"
            role="dialog"
            aria-modal="true"
            aria-labelledby="profile-edit-title"
          >
            {/* CLOSE */}

            <button
              type="button"
              className="profile-modal-close"
              onClick={closeEdit}
              disabled={saving}
              aria-label="Fermer"
            >
              <X size={18} />
            </button>

            {/* HEADER */}

            <div className="profile-modal-header">
              <div className="profile-modal-avatar-wrapper">
                <div className="profile-modal-avatar">
                  {photoPreview ? (
                    <img
                      src={photoPreview}
                      alt="Aperçu de la photo"
                    />
                  ) : (
                    <span>{initial}</span>
                  )}
                </div>

                <label
                  className="profile-camera-button"
                  title="Changer la photo"
                >
                  <Camera size={16} />

                  <input
                    type="file"
                    accept="image/*"
                    onChange={handlePhotoChange}
                    disabled={saving}
                  />
                </label>
              </div>

              <div>
                <h3 id="profile-edit-title">
                  Modifier le profil
                </h3>

                <p>
                  Modifiez vos informations personnelles.
                </p>
              </div>
            </div>

            {/* FORM */}

            <div className="profile-form">
              {/* PRÉNOM */}

              <div className="profile-field">
                <label htmlFor="profile-first-name">
                  Prénom
                </label>

                <input
                  id="profile-first-name"
                  type="text"
                  value={form.first_name}
                  onChange={(event) =>
                    updateField(
                      "first_name",
                      event.target.value
                    )
                  }
                  disabled={saving}
                  autoComplete="given-name"
                  className={
                    formErrors.first_name
                      ? "profile-input-error"
                      : ""
                  }
                  aria-invalid={
                    Boolean(formErrors.first_name)
                  }
                  aria-describedby={
                    formErrors.first_name
                      ? "profile-first-name-error"
                      : undefined
                  }
                />

                {formErrors.first_name && (
                  <small
                    id="profile-first-name-error"
                    className="profile-field-error"
                  >
                    {formErrors.first_name}
                  </small>
                )}
              </div>

              {/* NOM */}

              <div className="profile-field">
                <label htmlFor="profile-last-name">
                  Nom
                </label>

                <input
                  id="profile-last-name"
                  type="text"
                  value={form.last_name}
                  onChange={(event) =>
                    updateField(
                      "last_name",
                      event.target.value
                    )
                  }
                  disabled={saving}
                  autoComplete="family-name"
                  className={
                    formErrors.last_name
                      ? "profile-input-error"
                      : ""
                  }
                  aria-invalid={
                    Boolean(formErrors.last_name)
                  }
                  aria-describedby={
                    formErrors.last_name
                      ? "profile-last-name-error"
                      : undefined
                  }
                />

                {formErrors.last_name && (
                  <small
                    id="profile-last-name-error"
                    className="profile-field-error"
                  >
                    {formErrors.last_name}
                  </small>
                )}
              </div>

              {/* EMAIL */}

              <div className="profile-field profile-field-full">
                <label htmlFor="profile-email">
                  Email
                </label>

                <input
                  id="profile-email"
                  type="email"
                  value={form.email}
                  onChange={(event) =>
                    updateField(
                      "email",
                      event.target.value
                    )
                  }
                  disabled={saving}
                  autoComplete="email"
                  className={
                    formErrors.email
                      ? "profile-input-error"
                      : ""
                  }
                  aria-invalid={
                    Boolean(formErrors.email)
                  }
                  aria-describedby={
                    formErrors.email
                      ? "profile-email-error"
                      : undefined
                  }
                />

                {formErrors.email && (
                  <small
                    id="profile-email-error"
                    className="profile-field-error"
                  >
                    {formErrors.email}
                  </small>
                )}
              </div>
            </div>

            {/* ACTIONS */}

            <div className="profile-modal-actions">
              <button
                type="button"
                className="profile-cancel-button"
                onClick={closeEdit}
                disabled={saving}
              >
                Annuler
              </button>

              <button
                type="button"
                className="profile-save-button"
                onClick={saveProfile}
                disabled={saving}
              >
                <Check size={17} />

                {saving
                  ? "Enregistrement..."
                  : "Enregistrer"}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* ======================================================
          MODAL MOT DE PASSE
      ====================================================== */}

      {showPasswordModal && (
        <div
          className="profile-modal-overlay"
          onMouseDown={(event) => {
            if (
              event.target === event.currentTarget &&
              !changingPassword
            ) {
              closePasswordModal();
            }
          }}
        >
          <div
            className="profile-modal profile-password-modal"
            role="dialog"
            aria-modal="true"
            aria-labelledby="password-title"
          >
            {/* CLOSE */}

            <button
              type="button"
              className="profile-modal-close"
              onClick={closePasswordModal}
              disabled={changingPassword}
              aria-label="Fermer"
            >
              <X size={18} />
            </button>

            {/* HEADER */}

            <div className="profile-modal-header">
              <div className="profile-password-icon">
                <KeyRound size={24} />
              </div>

              <div>
                <h3 id="password-title">
                  Modifier le mot de passe
                </h3>

                <p>
                  Sécurisez votre compte avec un nouveau
                  mot de passe.
                </p>
              </div>
            </div>

            {/* FORM MOT DE PASSE */}

            <div className="profile-form profile-password-form">
              {/* ANCIEN MOT DE PASSE */}

              <div className="profile-field profile-field-full">
                <label htmlFor="old-password">
                  Ancien mot de passe
                </label>

                <div className="profile-password-input-wrapper">
                  <input
                    id="old-password"
                    type={
                      showOldPassword
                        ? "text"
                        : "password"
                    }
                    value={
                      passwordForm.old_password
                    }
                    onChange={(event) =>
                      updatePasswordField(
                        "old_password",
                        event.target.value
                      )
                    }
                    disabled={changingPassword}
                    autoComplete="current-password"
                    className={
                      passwordErrors.old_password
                        ? "profile-input-error"
                        : ""
                    }
                    aria-invalid={Boolean(
                      passwordErrors.old_password
                    )}
                    aria-describedby={
                      passwordErrors.old_password
                        ? "old-password-error"
                        : undefined
                    }
                  />

                  <button
                    type="button"
                    className="profile-password-toggle"
                    onClick={() =>
                      setShowOldPassword(
                        (previous) => !previous
                      )
                    }
                    disabled={changingPassword}
                    aria-label={
                      showOldPassword
                        ? "Masquer le mot de passe"
                        : "Afficher le mot de passe"
                    }
                  >
                    {showOldPassword ? (
                      <EyeOff size={18} />
                    ) : (
                      <Eye size={18} />
                    )}
                  </button>
                </div>

                {passwordErrors.old_password && (
                  <small
                    id="old-password-error"
                    className="profile-field-error"
                  >
                    {passwordErrors.old_password}
                  </small>
                )}
              </div>

              {/* NOUVEAU MOT DE PASSE */}

              <div className="profile-field profile-field-full">
                <label htmlFor="new-password">
                  Nouveau mot de passe
                </label>

                <div className="profile-password-input-wrapper">
                  <input
                    id="new-password"
                    type={
                      showNewPassword
                        ? "text"
                        : "password"
                    }
                    value={
                      passwordForm.new_password
                    }
                    onChange={(event) =>
                      updatePasswordField(
                        "new_password",
                        event.target.value
                      )
                    }
                    disabled={changingPassword}
                    autoComplete="new-password"
                    className={
                      passwordErrors.new_password
                        ? "profile-input-error"
                        : ""
                    }
                    aria-invalid={Boolean(
                      passwordErrors.new_password
                    )}
                    aria-describedby={
                      passwordErrors.new_password
                        ? "new-password-error"
                        : undefined
                    }
                  />

                  <button
                    type="button"
                    className="profile-password-toggle"
                    onClick={() =>
                      setShowNewPassword(
                        (previous) => !previous
                      )
                    }
                    disabled={changingPassword}
                    aria-label={
                      showNewPassword
                        ? "Masquer le mot de passe"
                        : "Afficher le mot de passe"
                    }
                  >
                    {showNewPassword ? (
                      <EyeOff size={18} />
                    ) : (
                      <Eye size={18} />
                    )}
                  </button>
                </div>

                {passwordErrors.new_password && (
                  <small
                    id="new-password-error"
                    className="profile-field-error"
                  >
                    {passwordErrors.new_password}
                  </small>
                )}

                <small className="profile-field-help">
                  Minimum 8 caractères.
                </small>
              </div>

              {/* CONFIRMATION */}

              <div className="profile-field profile-field-full">
                <label htmlFor="confirm-password">
                  Confirmer le nouveau mot de passe
                </label>

                <div className="profile-password-input-wrapper">
                  <input
                    id="confirm-password"
                    type={
                      showConfirmPassword
                        ? "text"
                        : "password"
                    }
                    value={
                      passwordForm.confirm_password
                    }
                    onChange={(event) =>
                      updatePasswordField(
                        "confirm_password",
                        event.target.value
                      )
                    }
                    disabled={changingPassword}
                    autoComplete="new-password"
                    className={
                      passwordErrors.confirm_password
                        ? "profile-input-error"
                        : ""
                    }
                    aria-invalid={Boolean(
                      passwordErrors.confirm_password
                    )}
                    aria-describedby={
                      passwordErrors.confirm_password
                        ? "confirm-password-error"
                        : undefined
                    }
                  />

                  <button
                    type="button"
                    className="profile-password-toggle"
                    onClick={() =>
                      setShowConfirmPassword(
                        (previous) => !previous
                      )
                    }
                    disabled={changingPassword}
                    aria-label={
                      showConfirmPassword
                        ? "Masquer le mot de passe"
                        : "Afficher le mot de passe"
                    }
                  >
                    {showConfirmPassword ? (
                      <EyeOff size={18} />
                    ) : (
                      <Eye size={18} />
                    )}
                  </button>
                </div>

                {passwordErrors.confirm_password && (
                  <small
                    id="confirm-password-error"
                    className="profile-field-error"
                  >
                    {
                      passwordErrors.confirm_password
                    }
                  </small>
                )}
              </div>
            </div>

            {/* ACTIONS */}

            <div className="profile-modal-actions">
              <button
                type="button"
                className="profile-cancel-button"
                onClick={closePasswordModal}
                disabled={changingPassword}
              >
                Annuler
              </button>

              <button
                type="button"
                className="profile-save-button"
                onClick={changePassword}
                disabled={changingPassword}
              >
                <KeyRound size={17} />

                {changingPassword
                  ? "Modification..."
                  : "Modifier le mot de passe"}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* ======================================================
          MODAL SUPPRESSION
      ====================================================== */}

      {showDeleteConfirm && (
        <div
          className="profile-modal-overlay"
          onMouseDown={(event) => {
            if (
              event.target === event.currentTarget
            ) {
              setShowDeleteConfirm(false);
            }
          }}
        >
          <div
            className="profile-delete-modal"
            role="alertdialog"
            aria-modal="true"
            aria-labelledby="profile-delete-title"
          >
            <div className="profile-delete-icon">
              <Trash2 size={24} />
            </div>

            <h3 id="profile-delete-title">
              Supprimer le compte
            </h3>

            <p>
              Voulez-vous vraiment supprimer votre
              compte ?
            </p>

            <p className="profile-delete-warning">
              Cette action est irréversible.
            </p>

            <div className="profile-modal-actions">
              <button
                type="button"
                className="profile-cancel-button"
                onClick={() =>
                  setShowDeleteConfirm(false)
                }
                disabled={deleting}
              >
                Annuler
              </button>

              <button
                type="button"
                className="profile-delete-confirm-button"
                onClick={deleteAccount}
                disabled={deleting}
              >
                <Trash2 size={17} />

                {deleting
                  ? "Suppression..."
                  : "Supprimer"}
              </button>
            </div>
          </div>
        </div>
      )}
    </>
  );
}