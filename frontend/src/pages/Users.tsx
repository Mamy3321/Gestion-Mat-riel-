import {
  useEffect,
  useMemo,
  useState,
} from "react";

import "../css/users.css";

import api, {
  apiError,
  endpoints,
  listData,
} from "../api/api";

import type { User } from "../types";

import {
  ConfirmDelete,
  Empty,
  Loading,
  PageHeader,
} from "../components/UI";

import {
  AlertTriangle,
  Check,
  ChevronLeft,
  ChevronRight,
  Edit3,
  X,
  ShieldCheck,
  Save,
  LoaderCircle,
} from "lucide-react";

const ITEMS_PER_PAGE = 7;

type PendingAction = {
  type: "approve" | "reject" | "delete";
  id: number;
  name: string;
};

type EditForm = {
  first_name: string;
  last_name: string;
  email: string;
  role: string;
  validation_status: string;
  is_active: boolean;
};

/*
 * =========================================================
 * PERMISSIONS
 * =========================================================
 */

type PermissionItem = {
  id: number;
  app_label: string;
  model: string;
  codename: string;
  name: string;
  permission: string;
};

type PermissionDefinition = {
  permission: string;
  label: string;
};

type PermissionGroup = {
  title: string;
  items: PermissionDefinition[];
};

const PERMISSION_GROUPS: PermissionGroup[] = [
  {
    title: "MATÉRIEL",
    items: [
      {
        permission: "inventory.view_materiel",
        label: "Voir matériel",
      },
      {
        permission: "inventory.add_materiel",
        label: "Ajouter matériel",
      },
      {
        permission: "inventory.change_materiel",
        label: "Modifier matériel",
      },
      {
        permission: "inventory.delete_materiel",
        label: "Supprimer matériel",
      },
    ],
  },

  {
    title: "PROJET / TOURNAGE",
    items: [
      {
        permission: "projet.view_projet",
        label: "Voir projet",
      },
      {
        permission: "projet.add_projet",
        label: "Créer projet",
      },
      {
        permission: "projet.change_projet",
        label: "Modifier projet",
      },
      {
        permission: "projet.delete_projet",
        label: "Supprimer projet",
      },
      {
        permission: "projet.gerer_equipe_projet",
        label: "Gérer équipe projet",
      },
    ],
  },

  {
    title: "SORTIE / ENTRÉE",
    items: [
      {
        permission: "reservation.sortie_materiel",
        label: "Sortie matériel",
      },
      {
        permission: "reservation.entree_materiel",
        label: "Entrée matériel",
      },
    ],
  },

  {
    title: "RÉSERVATION",
    items: [
      {
        permission: "reservation.view_reservation",
        label: "Voir réservation",
      },
      {
        permission: "reservation.add_reservation",
        label: "Créer réservation",
      },
      {
        permission: "reservation.change_reservation",
        label: "Modifier réservation",
      },
      {
        permission: "reservation.delete_reservation",
        label: "Supprimer réservation",
      },
      {
        permission: "reservation.gerer_reservation",
        label: "Gérer réservation",
      },
    ],
  },

  {
    title: "EMPRUNT",
    items: [
      {
        permission: "emprunt.view_emprunt",
        label: "Voir emprunt",
      },
      {
        permission: "emprunt.add_emprunt",
        label: "Créer emprunt",
      },
      {
        permission: "emprunt.change_emprunt",
        label: "Modifier / gérer emprunt",
      },
      {
        permission: "emprunt.delete_emprunt",
        label: "Supprimer emprunt",
      },
    ],
  },

  {
    title: "MAINTENANCE",
    items: [
      {
        permission: "inventory.view_maintenance",
        label: "Voir maintenance",
      },
      {
        permission: "inventory.add_maintenance",
        label: "Créer maintenance",
      },
      {
        permission: "inventory.change_maintenance",
        label: "Modifier / gérer maintenance",
      },
      {
        permission: "inventory.delete_maintenance",
        label: "Supprimer maintenance",
      },
    ],
  },
];

export default function Users() {
  const [items, setItems] =
    useState<User[]>([]);

  const [loading, setLoading] =
    useState(true);

  const [error, setError] =
    useState("");

  const [success, setSuccess] =
    useState("");

  const [processingId, setProcessingId] =
    useState<number | null>(null);

  const [currentPage, setCurrentPage] =
    useState(1);

  const [pendingAction, setPendingAction] =
    useState<PendingAction | null>(null);

  /*
   * =========================================================
   * MODIFICATION UTILISATEUR
   * =========================================================
   */

  const [editingUser, setEditingUser] =
    useState<User | null>(null);

  const [editForm, setEditForm] =
    useState<EditForm>({
      first_name: "",
      last_name: "",
      email: "",
      role: "utilisateur",
      validation_status: "pending",
      is_active: false,
    });

  const [savingEdit, setSavingEdit] =
    useState(false);

  /*
   * =========================================================
   * GESTION DES PERMISSIONS
   * =========================================================
   */

  const [permissionUser, setPermissionUser] =
    useState<User | null>(null);

  const [selectedPermissions, setSelectedPermissions] =
    useState<string[]>([]);

  const [loadingPermissions, setLoadingPermissions] =
    useState(false);

  const [savingPermissions, setSavingPermissions] =
    useState(false);

  /*
   * =========================================================
   * CHARGEMENT DES UTILISATEURS
   * =========================================================
   */

  async function load() {
    setLoading(true);
    setError("");

    try {
      const response =
        await api.get(
          endpoints.users
        );

      setItems(
        listData<User>(
          response.data
        )
      );

      setCurrentPage(1);
    } catch (err) {
      setError(
        apiError(
          err,
          "Impossible de charger les utilisateurs."
        )
      );
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    load();
  }, []);

  /*
   * =========================================================
   * MESSAGE DE SUCCÈS
   * =========================================================
   */

  function showSuccess(
    message: string
  ) {
    setSuccess(message);

    window.setTimeout(() => {
      setSuccess("");
    }, 3500);
  }

  /*
   * =========================================================
   * TRI
   * =========================================================
   */

  const sortedItems = useMemo(() => {
    return [...items].sort((a, b) => {
      const aPending =
        a.validation_status ===
        "pending";

      const bPending =
        b.validation_status ===
        "pending";

      if (
        aPending &&
        !bPending
      ) {
        return -1;
      }

      if (
        !aPending &&
        bPending
      ) {
        return 1;
      }

      return 0;
    });
  }, [items]);

  /*
   * =========================================================
   * PAGINATION
   * =========================================================
   */

  const totalPages = Math.max(
    1,
    Math.ceil(
      sortedItems.length /
        ITEMS_PER_PAGE
    )
  );

  const paginatedItems =
    useMemo(() => {
      const start =
        (currentPage - 1) *
        ITEMS_PER_PAGE;

      return sortedItems.slice(
        start,
        start + ITEMS_PER_PAGE
      );
    }, [
      sortedItems,
      currentPage,
    ]);

  useEffect(() => {
    if (
      currentPage >
      totalPages
    ) {
      setCurrentPage(
        totalPages
      );
    }
  }, [
    currentPage,
    totalPages,
  ]);

  /*
   * =========================================================
   * NOM UTILISATEUR
   * =========================================================
   */

  function getUserName(
    user: User
  ) {
    return (
      user.nom ||
      user.last_name ||
      user.username ||
      user.email ||
      "cet utilisateur"
    );
  }

  /*
   * =========================================================
   * DEMANDES DE CONFIRMATION
   * =========================================================
   */

  function askApprove(
    id: number,
    user: User
  ) {
    setError("");
    setSuccess("");

    setPendingAction({
      type: "approve",
      id,
      name: getUserName(user),
    });
  }

  function askReject(
    id: number,
    user: User
  ) {
    setError("");
    setSuccess("");

    setPendingAction({
      type: "reject",
      id,
      name: getUserName(user),
    });
  }

  function askDelete(
    id: number,
    user: User
  ) {
    setError("");
    setSuccess("");

    setPendingAction({
      type: "delete",
      id,
      name: getUserName(user),
    });
  }

  /*
   * =========================================================
   * OUVRIR MODIFICATION
   * =========================================================
   */

  function openEdit(
    user: User
  ) {
    setError("");
    setSuccess("");
    setPendingAction(null);
    setPermissionUser(null);

    setEditingUser(user);

    setEditForm({
      first_name:
        user.first_name ||
        user.prenom ||
        "",

      last_name:
        user.last_name ||
        user.nom ||
        "",

      email:
        user.email ||
        "",

      role:
        user.role === "admin"
          ? "admin"
          : user.role === "equipe"
          ? "equipe"
          : "utilisateur",

      validation_status:
        user.validation_status ||
        "pending",

      is_active:
        user.is_active !== undefined
          ? user.is_active
          : user.actif !== undefined
          ? user.actif
          : false,
    });
  }

  /*
   * =========================================================
   * FERMER MODIFICATION
   * =========================================================
   */

  function closeEdit() {
    if (savingEdit) {
      return;
    }

    setEditingUser(null);
  }

  /*
   * =========================================================
   * MODIFICATION FORMULAIRE
   * =========================================================
   */

  function updateEditField(
    field: keyof EditForm,
    value: string | boolean
  ) {
    setEditForm(
      (previous) => ({
        ...previous,
        [field]: value,
      })
    );
  }

  /*
   * =========================================================
   * ENREGISTRER MODIFICATION
   * =========================================================
   */

  async function saveEdit() {
    if (!editingUser) {
      return;
    }

    if (
      !editForm.first_name.trim() &&
      !editForm.last_name.trim()
    ) {
      setError(
        "Veuillez renseigner au moins le prénom ou le nom."
      );
      return;
    }

    if (!editForm.email.trim()) {
      setError(
        "L'adresse email est obligatoire."
      );
      return;
    }

    setSavingEdit(true);
    setError("");
    setSuccess("");

    try {
      await api.patch(
        `${endpoints.users}${editingUser.id}/`,
        {
          first_name:
            editForm.first_name.trim(),

          last_name:
            editForm.last_name.trim(),

          email:
            editForm.email.trim(),

          role:
            editForm.role,

          validation_status:
            editForm.validation_status,

          is_active:
            editForm.is_active,
        }
      );

      setEditingUser(null);

      await load();

      showSuccess(
        "Utilisateur modifié avec succès."
      );
    } catch (err) {
      setError(
        apiError(
          err,
          "Impossible de modifier cet utilisateur."
        )
      );
    } finally {
      setSavingEdit(false);
    }
  }

  /*
   * =========================================================
   * OUVRIR GESTION DES PERMISSIONS
   * =========================================================
   */

  async function openPermissions(
    user: User
  ) {
    /*
     * Les permissions personnalisées
     * sont réservées au rôle ÉQUIPE.
     */
    if (
      user.role !== "equipe"
    ) {
      return;
    }

    setError("");
    setSuccess("");
    setEditingUser(null);
    setPendingAction(null);

    setPermissionUser(user);
    setSelectedPermissions([]);
    setLoadingPermissions(true);

    try {
      const response =
        await api.get(
          `${endpoints.users}${user.id}/permissions/`
        );

      const permissions =
        response.data?.permissions;

      if (
        Array.isArray(permissions)
      ) {
        setSelectedPermissions(
          permissions
            .map(
              (
                item: PermissionItem
              ) =>
                item.permission
            )
            .filter(Boolean)
        );
      }
    } catch (err) {
      setPermissionUser(null);
      setSelectedPermissions([]);

      setError(
        apiError(
          err,
          "Impossible de charger les permissions de cet utilisateur."
        )
      );
    } finally {
      setLoadingPermissions(false);
    }
  }

  /*
   * =========================================================
   * FERMER PERMISSIONS
   * =========================================================
   */

  function closePermissions() {
    if (
      savingPermissions
    ) {
      return;
    }

    setPermissionUser(null);
    setSelectedPermissions([]);
  }

  /*
   * =========================================================
   * COCHER / DÉCOCHER UNE PERMISSION
   * =========================================================
   */

  function togglePermission(
    permission: string
  ) {
    setSelectedPermissions(
      (previous) => {
        if (
          previous.includes(
            permission
          )
        ) {
          return previous.filter(
            (item) =>
              item !==
              permission
          );
        }

        return [
          ...previous,
          permission,
        ];
      }
    );
  }

  /*
   * =========================================================
   * ENREGISTRER PERMISSIONS
   * =========================================================
   */

  async function savePermissions() {
    if (
      !permissionUser
    ) {
      return;
    }

    setSavingPermissions(true);
    setError("");
    setSuccess("");

    const userName =
      getUserName(
        permissionUser
      );

    try {
      await api.put(
        `${endpoints.users}${permissionUser.id}/permissions/set/`,
        {
          permissions:
            selectedPermissions,
        }
      );

      setPermissionUser(null);
      setSelectedPermissions([]);

      showSuccess(
        `Les permissions de ${userName} ont été mises à jour avec succès.`
      );
    } catch (err) {
      setError(
        apiError(
          err,
          "Impossible d'enregistrer les permissions."
        )
      );
    } finally {
      setSavingPermissions(false);
    }
  }

  /*
   * =========================================================
   * ANNULER CONFIRMATION
   * =========================================================
   */

  function cancelAction() {
    if (
      processingId !== null
    ) {
      return;
    }

    setPendingAction(null);
  }

  /*
   * =========================================================
   * CONFIRMER ACTION
   * =========================================================
   */

  async function confirmAction() {
    if (!pendingAction) {
      return;
    }

    const {
      type,
      id,
    } = pendingAction;

    setProcessingId(id);
    setError("");
    setSuccess("");

    try {
      /*
       * VALIDATION
       */

      if (
        type === "approve"
      ) {
        await api.post(
          `/users/${id}/approve/`
        );

        await load();

        showSuccess(
          "Compte validé avec succès."
        );
      }

      /*
       * REFUS
       */

      if (
        type === "reject"
      ) {
        await api.post(
          `/users/${id}/reject/`
        );

        await load();

        showSuccess(
          "Compte refusé avec succès."
        );
      }

      /*
       * SUPPRESSION
       */

      if (
        type === "delete"
      ) {
        await api.delete(
          `${endpoints.users}${id}/`
        );

        await load();

        showSuccess(
          "Utilisateur supprimé avec succès."
        );
      }

      setPendingAction(null);
    } catch (err) {
      setError(
        apiError(
          err,
          type === "approve"
            ? "Impossible de valider ce compte."
            : type === "reject"
            ? "Impossible de refuser ce compte."
            : "Impossible de supprimer cet utilisateur."
        )
      );

      setPendingAction(null);
    } finally {
      setProcessingId(null);
    }
  }

  /*
   * =========================================================
   * TITRE CONFIRMATION
   * =========================================================
   */

  function getConfirmationTitle() {
    if (!pendingAction) {
      return "";
    }

    switch (
      pendingAction.type
    ) {
      case "approve":
        return "Valider le compte";

      case "reject":
        return "Refuser le compte";

      case "delete":
        return "Supprimer l'utilisateur";

      default:
        return "Confirmer l'action";
    }
  }

  /*
   * =========================================================
   * MESSAGE CONFIRMATION
   * =========================================================
   */

  function getConfirmationMessage() {
    if (!pendingAction) {
      return "";
    }

    switch (
      pendingAction.type
    ) {
      case "approve":
        return `Voulez-vous vraiment valider le compte de « ${pendingAction.name} » ?`;

      case "reject":
        return `Voulez-vous vraiment refuser le compte de « ${pendingAction.name} » ?`;

      case "delete":
        return `Voulez-vous vraiment supprimer « ${pendingAction.name} » ? Cette action est irréversible.`;

      default:
        return "Voulez-vous vraiment effectuer cette action ?";
    }
  }

  /*
   * =========================================================
   * CLASSE CONFIRMATION
   * =========================================================
   */

  function getConfirmationClass() {
    if (!pendingAction) {
      return "";
    }

    switch (
      pendingAction.type
    ) {
      case "approve":
        return "users-confirm-approve";

      case "reject":
        return "users-confirm-reject";

      case "delete":
        return "users-confirm-delete";

      default:
        return "";
    }
  }

  /*
   * =========================================================
   * LABEL STATUT
   * =========================================================
   */

  function getStatusLabel(
    status?: string
  ) {
    switch (status) {
      case "approved":
        return "Validé";

      case "pending":
        return "En attente";

      case "rejected":
        return "Refusé";

      default:
        return status || "—";
    }
  }

  /*
   * =========================================================
   * LOADING
   * =========================================================
   */

  if (loading) {
    return (
      <>
        <PageHeader
          title="Utilisateurs"
          subtitle="Gestion des comptes et des validations"
        />

        <Loading />
      </>
    );
  }

  return (
    <>
      <PageHeader
        title="Utilisateurs"
        subtitle="Gestion des comptes et des validations"
      />

      {/* =====================================================
          GESTION DES PERMISSIONS ÉQUIPE
          ===================================================== */}

      {permissionUser && (
        <div
          className="users-confirmation-overlay"
          role="presentation"
          onMouseDown={(
            event
          ) => {
            if (
              event.target ===
                event.currentTarget &&
              !savingPermissions
            ) {
              closePermissions();
            }
          }}
        >
          <div
            className="users-confirmation-card users-permissions-card"
            role="dialog"
            aria-modal="true"
            aria-labelledby="users-permissions-title"
          >
            {/* FERMER */}

            <button
              type="button"
              className="users-confirmation-close"
              onClick={
                closePermissions
              }
              disabled={
                savingPermissions
              }
              aria-label="Fermer"
            >
              <X size={18} />
            </button>

            {/* ICÔNE */}

            {/* <div className="users-confirmation-icon users-permissions-icon">
              <ShieldCheck
                size={24}
              />
            </div> */}

            {/* TITRE */}

            <div className="users-confirmation-content">
              <h3 id="users-permissions-title">
                Permissions de l'équipe
              </h3>

              <p>
                Gérez les accès accordés à{" "}
                <strong>
                  {getUserName(
                    permissionUser
                  )}
                </strong>
                .
              </p>
            </div>

            {/* CHARGEMENT */}

            {loadingPermissions ? (
              <div className="users-permissions-loading">
                <LoaderCircle
                  size={24}
                  className="users-permissions-spinner"
                />

                <span>
                  Chargement des permissions...
                </span>
              </div>
            ) : (
              <div className="users-permissions-groups">
                {PERMISSION_GROUPS.map(
                  (
                    group
                  ) => (
                    <section
                      key={
                        group.title
                      }
                      className="users-permission-group"
                    >
                      <h4>
                        {
                          group.title
                        }
                      </h4>

                      <div className="users-permission-list">
                        {group.items.map(
                          (
                            item
                          ) => {
                            const checked =
                              selectedPermissions.includes(
                                item.permission
                              );

                            return (
                              <label
                                key={
                                  item.permission
                                }
                                className={`users-permission-item ${
                                  checked
                                    ? "is-checked"
                                    : ""
                                }`}
                              >
                                <input
                                  type="checkbox"
                                  checked={
                                    checked
                                  }
                                  onChange={() =>
                                    togglePermission(
                                      item.permission
                                    )
                                  }
                                  disabled={
                                    savingPermissions
                                  }
                                />

                                <span className="users-permission-check">
                                  {checked && (
                                    <Check
                                      size={
                                        14
                                      }
                                    />
                                  )}
                                </span>

                                <span className="users-permission-label">
                                  {
                                    item.label
                                  }
                                </span>
                              </label>
                            );
                          }
                        )}
                      </div>
                    </section>
                  )
                )}
              </div>
            )}

            {/* ACTIONS */}

            <div className="users-confirmation-actions">
              <button
                type="button"
                style={{marginBottom: "10px"}}
                className="users-confirmation-cancel"
                onClick={
                  closePermissions
                }
                disabled={
                  savingPermissions
                }
              >
                Annuler
              </button>

              <button
                type="button"
                className="users-confirmation-confirm users-permissions-save"
                onClick={
                  savePermissions
                }
                disabled={
                  loadingPermissions ||
                  savingPermissions
                }
              >
                {savingPermissions ? (
                  <>
                    <LoaderCircle
                      size={16}
                      className="users-permissions-spinner"
                    />

                    Enregistrement...
                  </>
                ) : (
                  <>
                    <Save
                      size={16}
                    />

                    Enregistrer
                  </>
                )}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* =====================================================
          MODIFICATION UTILISATEUR
          ===================================================== */}

      {editingUser && (
        <div
          className="users-confirmation-overlay"
          role="presentation"
          onMouseDown={(event) => {
            if (
              event.target ===
                event.currentTarget &&
              !savingEdit
            ) {
              closeEdit();
            }
          }}
        >
          <div
            className="users-confirmation-card users-edit-card"
            role="dialog"
            aria-modal="true"
            aria-labelledby="users-edit-title"
          >
            {/* FERMER */}

            <button
              type="button"
              className="users-confirmation-close"
              onClick={closeEdit}
              disabled={savingEdit}
              aria-label="Fermer"
            >
              <X size={18} />
            </button>

            {/* ICÔNE */}

            <div className="users-confirmation-icon users-edit-icon">
              <Edit3 size={24} />
            </div>

            {/* TITRE */}

            <div className="users-confirmation-content">
              <h3 id="users-edit-title">
                Modifier l'utilisateur
              </h3>

              <p>
                Modifiez les informations du
                compte puis cliquez sur
                « Enregistrer ».
              </p>
            </div>

            {/* FORMULAIRE */}

            <div className="users-edit-form">
              {/* PRÉNOM */}

              <div className="users-edit-field">
                <label htmlFor="edit-first-name">
                  Prénom
                </label>

                <input
                  id="edit-first-name"
                  type="text"
                  value={
                    editForm.first_name
                  }
                  onChange={(event) =>
                    updateEditField(
                      "first_name",
                      event.target.value
                    )
                  }
                  disabled={savingEdit}
                  autoComplete="given-name"
                />
              </div>

              {/* NOM */}

              <div className="users-edit-field">
                <label htmlFor="edit-last-name">
                  Nom
                </label>

                <input
                  id="edit-last-name"
                  type="text"
                  value={
                    editForm.last_name
                  }
                  onChange={(event) =>
                    updateEditField(
                      "last_name",
                      event.target.value
                    )
                  }
                  disabled={savingEdit}
                  autoComplete="family-name"
                />
              </div>

              {/* EMAIL */}

              <div className="users-edit-field users-edit-field-full">
                <label htmlFor="edit-email">
                  Email
                </label>

                <input
                  id="edit-email"
                  type="email"
                  value={
                    editForm.email
                  }
                  onChange={(event) =>
                    updateEditField(
                      "email",
                      event.target.value
                    )
                  }
                  disabled={savingEdit}
                  autoComplete="email"
                />
              </div>

              {/* RÔLE */}

              <div className="users-edit-field">
                <label htmlFor="edit-role">
                  Rôle
                </label>

                <select
                  id="edit-role"
                  value={
                    editForm.role
                  }
                  onChange={(event) =>
                    updateEditField(
                      "role",
                      event.target.value
                    )
                  }
                  disabled={savingEdit}
                >
                  <option value="utilisateur">
                    Utilisateur
                  </option>

                  <option value="equipe">
                    Équipe
                  </option>

                  <option value="admin">
                    Administrateur
                  </option>
                </select>
              </div>

              {/* VALIDATION */}

              <div className="users-edit-field">
                <label htmlFor="edit-validation">
                  Validation
                </label>

                <select
                  id="edit-validation"
                  value={
                    editForm.validation_status
                  }
                  onChange={(event) =>
                    updateEditField(
                      "validation_status",
                      event.target.value
                    )
                  }
                  disabled={savingEdit}
                >
                  <option value="pending">
                    En attente
                  </option>

                  <option value="approved">
                    Validé
                  </option>

                  <option value="rejected">
                    Refusé
                  </option>
                </select>
              </div>

              {/* ACTIF */}

              <label className="users-edit-active">
                <input
                  type="checkbox"
                  checked={
                    editForm.is_active
                  }
                  onChange={(event) =>
                    updateEditField(
                      "is_active",
                      event.target.checked
                    )
                  }
                  disabled={savingEdit}
                />

                <span>
                  Compte actif
                </span>
              </label>
            </div>

            {/* ACTIONS */}

            <div className="users-confirmation-actions">
              <button
                type="button"
                className="users-confirmation-cancel"
                onClick={closeEdit}
                disabled={savingEdit}
              >
                Annuler
              </button>

              <button
                type="button"
                className="users-confirmation-confirm users-edit-save"
                onClick={saveEdit}
                disabled={savingEdit}
              >
                {savingEdit
                  ? "Enregistrement..."
                  : "Enregistrer"}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* =====================================================
          CONFIRMATION CENTRÉE
          ===================================================== */}

      {pendingAction && (
        <div
          className="users-confirmation-overlay"
          role="presentation"
          onMouseDown={(event) => {
            if (
              event.target ===
                event.currentTarget &&
              processingId === null
            ) {
              cancelAction();
            }
          }}
        >
          <div
            className={`users-confirmation-card ${getConfirmationClass()}`}
            role="alertdialog"
            aria-modal="true"
            aria-labelledby="users-confirmation-title"
            aria-describedby="users-confirmation-message"
          >
            {/* ICÔNE */}

            <div className="users-confirmation-icon">
              {pendingAction.type ===
              "approve" ? (
                <Check size={25} />
              ) : pendingAction.type ===
                "reject" ? (
                <X size={25} />
              ) : (
                <AlertTriangle
                  size={25}
                />
              )}
            </div>

            {/* CONTENU */}

            <div className="users-confirmation-content">
              <h3 id="users-confirmation-title">
                {getConfirmationTitle()}
              </h3>

              <p id="users-confirmation-message">
                {getConfirmationMessage()}
              </p>
            </div>

            {/* ACTIONS */}

            <div className="users-confirmation-actions">
              <button
                type="button"
                className="users-confirmation-cancel"
                onClick={
                  cancelAction
                }
                disabled={
                  processingId !== null
                }
              >
                Annuler
              </button>

              <button
                type="button"
                className="users-confirmation-confirm"
                onClick={
                  confirmAction
                }
                disabled={
                  processingId !== null
                }
              >
                {processingId ===
                pendingAction.id
                  ? "Traitement..."
                  : "Confirmer"}
              </button>
            </div>

            {/* FERMER */}

            <button
              type="button"
              className="users-confirmation-close"
              onClick={
                cancelAction
              }
              disabled={
                processingId !== null
              }
              aria-label="Fermer"
            >
              <X size={18} />
            </button>
          </div>
        </div>
      )}

      {/* =====================================================
          MESSAGE ERREUR
          ===================================================== */}

      {error && (
        <div className="users-message users-message-error">
          <X size={18} />

          <span>
            {error}
          </span>

          <button
            type="button"
            onClick={() =>
              setError("")
            }
            aria-label="Fermer"
          >
            ×
          </button>
        </div>
      )}

      {/* =====================================================
          MESSAGE SUCCÈS
          ===================================================== */}

      {success && (
        <div className="users-message users-message-success">
          <Check size={18} />

          <span>
            {success}
          </span>

          <button
            type="button"
            onClick={() =>
              setSuccess("")
            }
            aria-label="Fermer"
          >
            ×
          </button>
        </div>
      )}

      {/* =====================================================
          TABLEAU VIDE
          ===================================================== */}

      {items.length === 0 ? (
        <Empty />
      ) : (
        <>
          {/* =================================================
              TABLEAU
              ================================================= */}

          <div className="table-card">
            <table>
              <thead>
                <tr>
                  <th>
                    Nom
                  </th>

                  <th>
                    Prénom
                  </th>

                  <th>
                    Email
                  </th>

                  <th>
                    Rôle
                  </th>

                  <th>
                    Validation
                  </th>

                  <th>
                    Actif
                  </th>

                  <th>
                    Actions
                  </th>
                </tr>
              </thead>

              <tbody>
                {paginatedItems.map(
                  (u) => {
                    const pending =
                      u.validation_status ===
                      "pending";

                    const processing =
                      processingId ===
                      u.id;

                    return (
                      <tr
                        key={u.id}
                        className={
                          pending
                            ? "user-row-pending"
                            : ""
                        }
                      >
                        {/* NOM */}

                        <td>
                          {u.nom ||
                            u.last_name ||
                            "—"}
                        </td>

                        {/* PRÉNOM */}

                        <td>
                          {u.prenom ||
                            u.first_name ||
                            "—"}
                        </td>

                        {/* EMAIL */}

                        <td>
                          {u.email}
                        </td>

                        {/* ROLE */}

                        <td>
                          {u.role ===
                          "admin"
                            ? "Administrateur"
                            : u.role ===
                              "equipe"
                            ? "Équipe"
                            : "Utilisateur"}
                        </td>

                        {/* VALIDATION */}

                        <td>
                          <span
                            className={`chip ${
                              pending
                                ? "pending"
                                : u.validation_status ===
                                  "approved"
                                ? "approved"
                                : "rejected"
                            }`}
                          >
                            {getStatusLabel(
                              u.validation_status
                            )}
                          </span>
                        </td>

                        {/* ACTIF */}

                        <td>
                          {u.actif ===
                            false ||
                          u.is_active ===
                            false
                            ? "Non"
                            : "Oui"}
                        </td>

                        {/* ACTIONS */}

                        <td>
                          <div className="actions">
                            {/* PERMISSIONS ÉQUIPE */}

                            {u.role ===
                              "equipe" && (
                              <button
                                type="button"
                                className="user-permissions-button"
                                disabled={
                                  processing ||
                                  pendingAction !==
                                    null ||
                                  editingUser !==
                                    null ||
                                  permissionUser !==
                                    null
                                }
                                onClick={() =>
                                  openPermissions(
                                    u
                                  )
                                }
                                title="Gérer les permissions"
                                aria-label={`Gérer les permissions de ${getUserName(
                                  u
                                )}`}
                              >
                                <ShieldCheck
                                  size={
                                    16
                                  }
                                />
                              </button>
                            )}

                            {/* MODIFIER */}

                            <button
                              type="button"
                              className="user-edit-button"
                              disabled={
                                processing ||
                                pendingAction !==
                                  null ||
                                editingUser !==
                                  null ||
                                permissionUser !==
                                  null
                              }
                              onClick={() =>
                                openEdit(u)
                              }
                              title="Modifier l'utilisateur"
                            >
                              <Edit3
                                size={16}
                              />
                            </button>

                            {/* VALIDER */}

                            {pending && (
                              <button
                                type="button"
                                className="user-approve-button"
                                disabled={
                                  processing ||
                                  pendingAction !==
                                    null ||
                                  editingUser !==
                                    null ||
                                  permissionUser !==
                                    null
                                }
                                onClick={() =>
                                  askApprove(
                                    u.id,
                                    u
                                  )
                                }
                                title="Valider le compte"
                              >
                                <Check
                                  size={16}
                                />
                              </button>
                            )}

                            {/* REFUSER */}

                            {pending && (
                              <button
                                type="button"
                                className="user-reject-button"
                                disabled={
                                  processing ||
                                  pendingAction !==
                                    null ||
                                  editingUser !==
                                    null ||
                                  permissionUser !==
                                    null
                                }
                                onClick={() =>
                                  askReject(
                                    u.id,
                                    u
                                  )
                                }
                                title="Refuser le compte"
                              >
                                <X
                                  size={16}
                                />
                              </button>
                            )}

                            {/* SUPPRIMER */}

                            <div
                              className={
                                pendingAction !==
                                  null ||
                                editingUser !==
                                  null ||
                                permissionUser !==
                                  null
                                  ? "user-delete-disabled"
                                  : ""
                              }
                            >
                              <ConfirmDelete
                                onClick={() => {
                                  if (
                                    pendingAction ===
                                      null &&
                                    editingUser ===
                                      null &&
                                    permissionUser ===
                                      null
                                  ) {
                                    askDelete(
                                      u.id,
                                      u
                                    );
                                  }
                                }}
                              />
                            </div>
                          </div>
                        </td>
                      </tr>
                    );
                  }
                )}
              </tbody>
            </table>
          </div>

          {/* =================================================
              PAGINATION
              ================================================= */}

          {sortedItems.length >
            ITEMS_PER_PAGE && (
            <div className="users-pagination">
              {/* GAUCHE */}

              <div className="users-pagination-left" style={{marginRight: "auto"}}>
                <button
                  type="button"
                  className="users-pagination-button"
                  disabled={
                    currentPage ===
                    1
                  }
                  onClick={() =>
                    setCurrentPage(
                      (page) =>
                        Math.max(
                          1,
                          page - 1
                        )
                    )
                  }
                >
                  <ChevronLeft
                    size={17}
                  />

                  <span>
                    Précédent
                  </span>
                </button>
              </div>

              {/* CENTRE */}

              <div className="users-pagination-center">
                <span className="users-pagination-page">
                  Page{" "}
                  <strong>
                    {currentPage}
                  </strong>{" "}
                  /{" "}
                  <strong>
                    {totalPages}
                  </strong>
                </span>
              </div>

              {/* DROITE */}

              <div className="users-pagination-right" style={{marginLeft: "auto"}}>
                <button
                  type="button"
                  className="users-pagination-button"
                  disabled={
                    currentPage ===
                    totalPages
                  }
                  onClick={() =>
                    setCurrentPage(
                      (page) =>
                        Math.min(
                          totalPages,
                          page + 1
                        )
                    )
                  }
                >
                  <span>
                    Suivant
                  </span>

                  <ChevronRight
                    size={17}
                  />
                </button>
              </div>
            </div>
          )}
        </>
      )}
    </>
  );
}