import {
  useEffect,
  useState,
} from "react";

import "../css/notifications.css";

import {
  Bell,
  Check,
  CheckCheck,
  Send,
  Trash2,
  X,
} from "lucide-react";

import api, {
  apiError,
  endpoints,
  listData,
} from "../api/api";

import type {
  Notification,
  User,
} from "../types";

import {
  Button,
  Empty,
  Loading,
  PageHeader,
} from "../components/UI";

import { useAuth } from "../auth/AuthContext";


/* =========================================================
   TYPES
========================================================= */

type RecipientType =
  | "tout_le_monde"
  | "administrateur"
  | "equipe"
  | "utilisateur";

type NotificationForm = {
  destinataire: RecipientType;
  cible: string;
  titre: string;
  message: string;
};

type FieldErrors = {
  destinataire?: string;
  cible?: string;
  titre?: string;
  message?: string;
};


/* =========================================================
   HELPERS
========================================================= */

function userDisplayName(user: User) {
  return (
    user.nom ||
    user.prenom ||
    user.first_name ||
    user.last_name ||
    user.username ||
    user.email ||
    `Utilisateur #${user.id}`
  );
}


/* =========================================================
   COMPONENT
========================================================= */

export default function Notifications() {
  const { isAdmin } = useAuth();


  /* =======================================================
     STATES
  ======================================================= */

  const [items, setItems] =
    useState<Notification[]>([]);

  const [users, setUsers] =
    useState<User[]>([]);

  const [loading, setLoading] =
    useState(true);

  const [loadingUsers, setLoadingUsers] =
    useState(false);

  const [error, setError] =
    useState("");

  const [success, setSuccess] =
    useState("");

  const [showAddModal, setShowAddModal] =
    useState(false);

  const [
    notificationToDelete,
    setNotificationToDelete,
  ] = useState<Notification | null>(null);

  const [sending, setSending] =
    useState(false);

  const [deletingId, setDeletingId] =
    useState<number | null>(null);

  const [readingId, setReadingId] =
    useState<number | null>(null);

  const [markingAll, setMarkingAll] =
    useState(false);

  const [fieldErrors, setFieldErrors] =
    useState<FieldErrors>({});

  const [form, setForm] =
    useState<NotificationForm>({
      destinataire: "tout_le_monde",
      cible: "tous",
      titre: "",
      message: "",
    });


  /* =======================================================
     SUCCESS / ERROR
  ======================================================= */

  function showSuccess(
    message: string,
  ) {
    setError("");
    setSuccess(message);

    window.setTimeout(() => {
      setSuccess("");
    }, 3500);
  }


  function showError(
    message: string,
  ) {
    setSuccess("");
    setError(message);

    window.setTimeout(() => {
      setError("");
    }, 4500);
  }


  /* =======================================================
     LOAD NOTIFICATIONS
  ======================================================= */

  async function load() {
    setLoading(true);
    setError("");

    try {
      const response =
        await api.get(
          endpoints.notifications,
          {
            params: {
              cache: false,
            },
          },
        );

      setItems(
        listData<Notification>(
          response.data,
        ),
      );
    } catch (err) {
      showError(
        apiError(
          err,
          "Impossible de charger les notifications.",
        ),
      );
    } finally {
      setLoading(false);
    }
  }


  /* =======================================================
     LOAD USERS — ADMIN
  ======================================================= */

  async function loadUsers() {
    if (!isAdmin) {
      return;
    }

    setLoadingUsers(true);

    try {
      const response =
        await api.get(
          endpoints.users,
        );

      setUsers(
        listData<User>(
          response.data,
        ),
      );
    } catch (err) {
      showError(
        apiError(
          err,
          "Impossible de charger les utilisateurs.",
        ),
      );
    } finally {
      setLoadingUsers(false);
    }
  }


  /* =======================================================
     INITIAL LOAD
  ======================================================= */

  useEffect(() => {
    void load();
  }, []);


  /* =======================================================
     NOTIFICATIONS UPDATED
  ======================================================= */

  useEffect(() => {
    function handleNotificationsUpdated() {
      void load();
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


  /* =======================================================
     OPEN ADD MODAL
  ======================================================= */

  async function openAddModal() {
    setError("");
    setSuccess("");
    setFieldErrors({});

    setForm({
      destinataire: "tout_le_monde",
      cible: "tous",
      titre: "",
      message: "",
    });

    setShowAddModal(true);

    await loadUsers();
  }


  /* =======================================================
     CLOSE ADD MODAL
  ======================================================= */

  function closeAddModal() {
    if (sending) {
      return;
    }

    setShowAddModal(false);

    setFieldErrors({});

    setForm({
      destinataire: "tout_le_monde",
      cible: "tous",
      titre: "",
      message: "",
    });
  }


  /* =======================================================
     CHANGE RECIPIENT
  ======================================================= */

  function changeRecipient(
    value: RecipientType,
  ) {
    setFieldErrors((current) => ({
      ...current,
      destinataire: "",
      cible: "",
    }));

    setForm((previous) => ({
      ...previous,
      destinataire: value,
      cible: "tous",
    }));
  }


  /* =======================================================
     CHANGE FORM
  ======================================================= */

  function updateForm(
    field:
      | "cible"
      | "titre"
      | "message",
    value: string,
  ) {
    setForm((previous) => ({
      ...previous,
      [field]: value,
    }));

    setFieldErrors((current) => ({
      ...current,
      [field]: "",
    }));
  }


  /* =======================================================
     SEND NOTIFICATION
  ======================================================= */

  async function sendNotification() {
    const titre =
      form.titre.trim();

    const message =
      form.message.trim();

    const errors: FieldErrors = {};


    /* Titre */

    if (!titre) {
      errors.titre =
        "Le titre est obligatoire.";
    }


    /* Message */

    if (!message) {
      errors.message =
        "Le message est obligatoire.";
    }


    /* Destinataire */

    if (!form.destinataire) {
      errors.destinataire =
        "Le destinataire est obligatoire.";
    }


    /* Cible */

    if (
      form.destinataire !==
        "tout_le_monde" &&
      !form.cible
    ) {
      errors.cible =
        "Veuillez sélectionner un destinataire.";
    }


    if (
      Object.keys(errors).length > 0
    ) {
      setFieldErrors(errors);
      return;
    }


    setSending(true);
    setError("");
    setSuccess("");
    setFieldErrors({});


    try {
      await api.post(
        `${endpoints.notifications}envoyer/`,
        {
          destinataire:
            form.destinataire,

          cible:
            form.cible || "tous",

          titre,

          message,
        },
      );


      /* Fermer */

      setShowAddModal(false);


      /* Reset */

      setForm({
        destinataire:
          "tout_le_monde",

        cible: "tous",

        titre: "",

        message: "",
      });

      setFieldErrors({});


      /* Confirmation */

      showSuccess(
        "Notification envoyée avec succès.",
      );


      /*
       * Recharger la liste.
       */
      await load();


      /*
       * Informer le Layout qu'une
       * modification des notifications
       * vient d'avoir lieu.
       */
      window.dispatchEvent(
        new Event(
          "notifications-updated",
        ),
      );

    } catch (err) {
      showError(
        apiError(
          err,
          "Impossible d'envoyer la notification.",
        ),
      );
    } finally {
      setSending(false);
    }
  }


  /* =======================================================
     MARK ONE AS READ
  ======================================================= */

  async function markRead(
    id: number,
  ) {
    setReadingId(id);
    setError("");

    try {
      await api.post(
        `${endpoints.notifications}${id}/lire/`,
      );


      /*
       * Mise à jour immédiate
       * de la notification.
       */
      setItems((current) =>
        current.map(
          (notification) =>
            notification.id === id
              ? {
                  ...notification,
                  lu: true,
                }
              : notification,
        ),
      );


      /*
       * Informer le Layout
       * immédiatement.
       *
       * Le badge est donc recalculé
       * sans attendre le polling.
       */
      window.dispatchEvent(
        new Event(
          "notifications-updated",
        ),
      );


      showSuccess(
        "Notification marquée comme lue.",
      );

    } catch (err) {
      showError(
        apiError(
          err,
          "Impossible de marquer la notification comme lue.",
        ),
      );
    } finally {
      setReadingId(null);
    }
  }


  /* =======================================================
     MARK ALL AS READ
  ======================================================= */

  async function markAllRead() {
    setMarkingAll(true);
    setError("");

    try {
      await api.post(
        `${endpoints.notifications}tout-lire/`,
      );


      /*
       * Mise à jour immédiate
       * de toutes les notifications.
       */
      setItems((current) =>
        current.map(
          (notification) => ({
            ...notification,
            lu: true,
          }),
        ),
      );


      /*
       * Informer le Layout.
       */
      window.dispatchEvent(
        new Event(
          "notifications-updated",
        ),
      );


      showSuccess(
        "Toutes les notifications ont été marquées comme lues.",
      );

    } catch (err) {
      showError(
        apiError(
          err,
          "Impossible de marquer toutes les notifications comme lues.",
        ),
      );
    } finally {
      setMarkingAll(false);
    }
  }


  /* =======================================================
     OPEN DELETE CONFIRMATION
  ======================================================= */

  function openDeleteConfirmation(
    notification: Notification,
  ) {
    setError("");
    setSuccess("");

    setNotificationToDelete(
      notification,
    );
  }


  /* =======================================================
     CLOSE DELETE CONFIRMATION
  ======================================================= */

  function closeDeleteConfirmation() {
    if (deletingId !== null) {
      return;
    }

    setNotificationToDelete(
      null,
    );
  }


  /* =======================================================
     DELETE NOTIFICATION
  ======================================================= */

  async function remove(
    id: number,
  ) {
    setDeletingId(id);
    setError("");

    try {
      await api.delete(
        `${endpoints.notifications}${id}/`,
      );


      /*
       * Suppression immédiate
       * dans l'interface.
       */
      setItems((current) =>
        current.filter(
          (notification) =>
            notification.id !== id,
        ),
      );


      /*
       * Fermer le modal.
       */
      setNotificationToDelete(
        null,
      );


      /*
       * Informer le Layout.
       *
       * Si la notification supprimée
       * était non lue, le badge
       * sera immédiatement recalculé.
       */
      window.dispatchEvent(
        new Event(
          "notifications-updated",
        ),
      );


      showSuccess(
        "Notification supprimée avec succès.",
      );

    } catch (err) {
      showError(
        apiError(
          err,
          "Impossible de supprimer cette notification.",
        ),
      );
    } finally {
      setDeletingId(null);
    }
  }


  /* =======================================================
     FILTER USERS BY ROLE
  ======================================================= */

  const filteredUsers =
    users.filter((user) => {

      if (
        form.destinataire ===
        "administrateur"
      ) {
        return user.role === "admin";
      }

      if (
        form.destinataire ===
        "equipe"
      ) {
        return user.role === "equipe";
      }

      if (
        form.destinataire ===
        "utilisateur"
      ) {
        return user.role === "utilisateur";
      }

      return false;
    });


  /* =======================================================
     RENDER
  ======================================================= */

  return (
    <>
      {/* =====================================================
          HEADER
      ===================================================== */}

      <PageHeader
        title="Notifications"
        subtitle="Consultez les alertes et informations"
        action={
          <div className="notification-header-actions">

            {/* TOUT LIRE */}

            {items.some(
              (item) => !item.lu,
            ) && (
              <Button
                variant="secondary"
                onClick={markAllRead}
                disabled={markingAll}
              >
                <CheckCheck
                  size={17}
                />

                {markingAll
                  ? "Traitement..."
                  : "Tout lire"}
              </Button>
            )}


            {/* AJOUT ADMIN */}

            {isAdmin && (
              <Button
                onClick={
                  openAddModal
                }
              >
                <Send size={17} />

                Ajouter
              </Button>
            )}

          </div>
        }
      />


      {/* =====================================================
          SUCCESS
      ===================================================== */}

      {success && (
        <div className="notification-message notification-message-success">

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
          ERROR
      ===================================================== */}

      {error && (
        <div className="notification-message notification-message-error">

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
          LIST
      ===================================================== */}

      {loading ? (
        <Loading />

      ) : items.length === 0 ? (
        <Empty
          text="Aucune notification."
        />

      ) : (
        <div className="notification-list">

          {items.map(
            (notification) => (
              <div
                className={`notification-card ${
                  notification.lu
                    ? "read"
                    : ""
                }`}
                key={
                  notification.id
                }
              >

                {/* ICON */}

                <div className="notification-icon">
                  <Bell size={19} />
                </div>


                {/* BODY */}

                <div className="notification-body">

                  <strong>
                    {notification.titre ||
                      "Notification"}
                  </strong>

                  <p>
                    {notification.message}
                  </p>

                  <small>
                    {notification.created
                      ? new Date(
                          notification.created,
                        ).toLocaleString(
                          "fr-FR",
                        )
                      : ""}
                  </small>

                </div>


                {/* ACTIONS */}

                <div className="notification-actions">

                  {/* MARK READ */}

                  {!notification.lu && (
                    <button
                      type="button"
                      disabled={
                        readingId ===
                        notification.id
                      }
                      onClick={() =>
                        markRead(
                          notification.id,
                        )
                      }
                      title="Marquer comme lue"
                    >
                      <CheckCheck
                        size={18}
                      />
                    </button>
                  )}


                  {/* DELETE */}

                  <button
                    type="button"
                    disabled={
                      deletingId ===
                      notification.id
                    }
                    onClick={() =>
                      openDeleteConfirmation(
                        notification,
                      )
                    }
                    title="Supprimer"
                  >
                    <Trash2
                      size={18}
                    />
                  </button>

                </div>

              </div>
            ),
          )}

        </div>
      )}


      {/* =====================================================
          DELETE CONFIRMATION MODAL
      ===================================================== */}

      {notificationToDelete && (
        <div
          className="notification-confirm-overlay"
          onMouseDown={(event) => {
            if (
              event.target ===
                event.currentTarget &&
              deletingId === null
            ) {
              closeDeleteConfirmation();
            }
          }}
        >

          <div
            className="notification-confirm-modal"
            role="dialog"
            aria-modal="true"
            aria-labelledby="notification-confirm-title"
          >

            {/* ICON */}

            <div className="notification-confirm-icon">
              <Trash2 size={24} />
            </div>


            {/* TITLE */}

            <h3 id="notification-confirm-title">
              Supprimer la notification ?
            </h3>


            {/* MESSAGE */}

            <p>
              Voulez-vous vraiment supprimer
              cette notification ?
              <br />
              Cette action est irréversible.
            </p>


            {/* ACTIONS */}

            <div className="notification-confirm-actions">

              <button
                type="button"
                className="notification-confirm-cancel"
                onClick={
                  closeDeleteConfirmation
                }
                disabled={
                  deletingId !== null
                }
              >
                Annuler
              </button>


              <button
                type="button"
                className="notification-confirm-delete"
                onClick={() =>
                  remove(
                    notificationToDelete.id,
                  )
                }
                disabled={
                  deletingId !== null
                }
              >

                <Trash2 size={17} />

                {deletingId !== null
                  ? "Suppression..."
                  : "Supprimer"}

              </button>

            </div>

          </div>

        </div>
      )}


      {/* =====================================================
          ADD NOTIFICATION MODAL
      ===================================================== */}

      {showAddModal && (
        <div
          className="notification-modal-overlay"
          onMouseDown={(event) => {
            if (
              event.target ===
                event.currentTarget &&
              !sending
            ) {
              closeAddModal();
            }
          }}
        >

          <div
            className="notification-modal"
            role="dialog"
            aria-modal="true"
            aria-labelledby="notification-modal-title"
          >

            {/* CLOSE */}

            <button
              type="button"
              className="notification-modal-close"
              onClick={
                closeAddModal
              }
              disabled={sending}
              aria-label="Fermer"
            >
              <X size={18} />
            </button>


            {/* HEADER */}

            <div className="notification-modal-header">

              <div className="notification-modal-icon">
                <Bell size={23} />
              </div>

              <div>

                <h3 id="notification-modal-title">
                  Ajouter une notification
                </h3>

                <p>
                  Envoyer une notification
                  aux utilisateurs.
                </p>

              </div>

            </div>


            {/* FORM */}

            <div className="notification-form">

              {/* DESTINATAIRE */}

              <div className="notification-field">

                <label htmlFor="notification-recipient">
                  Destinataire
                </label>

                <select
                  id="notification-recipient"
                  value={
                    form.destinataire
                  }
                  onChange={(event) =>
                    changeRecipient(
                      event.target
                        .value as RecipientType,
                    )
                  }
                  disabled={sending}
                >

                  <option value="tout_le_monde">
                    Tout le monde
                  </option>

                  <option value="administrateur">
                    Administrateurs
                  </option>

                  <option value="equipe">
                    Équipe
                  </option>

                  <option value="utilisateur">
                    Utilisateurs
                  </option>

                </select>

                {fieldErrors.destinataire && (
                  <span className="notification-field-error">
                    {fieldErrors.destinataire}
                  </span>
                )}

              </div>


              {/* CIBLE */}

              {form.destinataire !==
                "tout_le_monde" && (
                <div className="notification-field">

                  <label htmlFor="notification-target">
                    Destinataire
                  </label>

                  <select
                    id="notification-target"
                    value={
                      form.cible
                    }
                    onChange={(event) =>
                      updateForm(
                        "cible",
                        event.target
                          .value,
                      )
                    }
                    disabled={
                      sending ||
                      loadingUsers
                    }
                  >

                    <option value="">
                      {loadingUsers
                        ? "Chargement..."
                        : "Sélectionner un destinataire"}
                    </option>


                    {form.destinataire ===
                      "administrateur" && (
                      <option value="tous">
                        Tous les administrateurs
                      </option>
                    )}


                    {form.destinataire ===
                      "equipe" && (
                      <option value="tous">
                        Toute l'équipe
                      </option>
                    )}


                    {form.destinataire ===
                      "utilisateur" && (
                      <option value="tous">
                        Tous les utilisateurs
                      </option>
                    )}


                    {filteredUsers.map(
                      (user) => (
                        <option
                          key={user.id}
                          value={String(
                            user.id,
                          )}
                        >
                          {userDisplayName(
                            user,
                          )}
                          {" — "}
                          {user.email}
                        </option>
                      ),
                    )}

                  </select>


                  {fieldErrors.cible && (
                    <span className="notification-field-error">
                      {fieldErrors.cible}
                    </span>
                  )}

                </div>
              )}


              {/* TITRE */}

              <div className="notification-field">

                <label htmlFor="notification-title">
                  Titre
                </label>

                <input
                  id="notification-title"
                  type="text"
                  value={
                    form.titre
                  }
                  onChange={(event) =>
                    updateForm(
                      "titre",
                      event.target
                        .value,
                    )
                  }
                  placeholder="Ex. Information importante"
                  disabled={sending}
                  maxLength={255}
                />

                {fieldErrors.titre && (
                  <span className="notification-field-error">
                    {fieldErrors.titre}
                  </span>
                )}

              </div>


              {/* MESSAGE */}

              <div className="notification-field">

                <label htmlFor="notification-message">
                  Message
                </label>

                <textarea
                  id="notification-message"
                  value={
                    form.message
                  }
                  onChange={(event) =>
                    updateForm(
                      "message",
                      event.target
                        .value,
                    )
                  }
                  placeholder="Écrivez votre notification..."
                  disabled={sending}
                  rows={5}
                />

                {fieldErrors.message && (
                  <span className="notification-field-error">
                    {fieldErrors.message}
                  </span>
                )}

              </div>

            </div>


            {/* ACTIONS */}

            <div className="notification-modal-actions">

              <button
                type="button"
                className="notification-cancel-button"
                onClick={
                  closeAddModal
                }
                disabled={sending}
              >
                Annuler
              </button>

              <button
                type="button"
                className="notification-send-button"
                onClick={
                  sendNotification
                }
                disabled={
                  sending
                }
              >

                <Send size={17} />

                {sending
                  ? "Envoi..."
                  : "Envoyer"}

              </button>

            </div>

          </div>

        </div>
      )}

    </>
  );
}