import {
  useEffect,
  useMemo,
  useState,
} from "react";

import {
  CheckCircle2,
  ChevronLeft,
  ChevronRight,
  Eye,
  Pencil,
  Plus,
  Search,
  Trash2,
  X,
  XCircle,
} from "lucide-react";

import {
  Link,
} from "react-router-dom";

import "../css/projects.css";

import api, {
  apiError,
  endpoints,
  listData,
} from "../api/api";

import type {
  Projet,
} from "../types";

import {
  Button,
  Empty,
  Loading,
} from "../components/UI";

import ProjetForm from "../components/ProjetForm";

import {
  useAuth,
} from "../auth/AuthContext";


/* ============================================================
   TYPES
============================================================ */

type ProjetStatut =
  | "a_preparer"
  | "en_cours"
  | "termine";

type StatutFilter =
  ProjetStatut;

type NotificationType =
  | "success"
  | "error"
  | "warning";

type NotificationState = {
  message: string;
  type: NotificationType;
};


/* ============================================================
   CONSTANTES
============================================================ */

const PROJECTS_PER_PAGE = 8;


/* ============================================================
   NORMALISATION STATUT
============================================================ */

function normalizeStatut(
  project: Projet,
): ProjetStatut {

  const projectWithStatus =
    project as Projet & {
      statut?: string;
      statut_normalise?: string;
    };

  const rawStatus =
    projectWithStatus.statut_normalise ??
    projectWithStatus.statut ??
    "";

  const statut = String(rawStatus)
    .trim()
    .toLowerCase()
    .normalize("NFD")
    .replace(
      /[\u0300-\u036f]/g,
      "",
    )
    .replace(
      /[\s-]+/g,
      "_",
    );


  /* ==========================================================
     PREPARATION
  ========================================================== */

  if (
    statut === "preparation" ||
    statut === "en_preparation" ||
    statut === "a_preparer" ||
    statut === "planifie" ||
    statut === "planned"
  ) {
    return "a_preparer";
  }


  /* ==========================================================
     EN COURS
  ========================================================== */

  if (
    statut === "en_cours" ||
    statut === "encours" ||
    statut === "en_tournage" ||
    statut === "tournage" ||
    statut === "en_cours_de_tournage" ||
    statut === "active"
  ) {
    return "en_cours";
  }


  /* ==========================================================
     TERMINE
  ========================================================== */

  if (
    statut === "termine" ||
    statut === "terminee" ||
    statut === "termines" ||
    statut === "terminees" ||
    statut === "finished" ||
    statut === "completed"
  ) {
    return "termine";
  }


  /* ==========================================================
     FALLBACK SÉCURISÉ
  ========================================================== */

  return "a_preparer";
}


/* ============================================================
   LABEL STATUT
============================================================ */

function statutLabel(
  statut: ProjetStatut,
): string {

  switch (statut) {

    case "en_cours":
      return "En cours";

    case "termine":
      return "Terminé";

    case "a_preparer":
    default:
      return "À préparer";
  }
}


/* ============================================================
   FORMAT DATE
============================================================ */

function formatDate(
  value?: string,
): string {

  if (!value) {
    return "—";
  }


  const match =
    value.match(
      /^(\d{4})-(\d{2})-(\d{2})/,
    );


  if (match) {
    return `${match[3]}/${match[2]}/${match[1]}`;
  }


  const date =
    new Date(value);


  if (
    Number.isNaN(
      date.getTime(),
    )
  ) {
    return value;
  }


  const day =
    String(
      date.getDate(),
    ).padStart(2, "0");


  const month =
    String(
      date.getMonth() + 1,
    ).padStart(2, "0");


  const year =
    date.getFullYear();


  return `${day}/${month}/${year}`;
}


/* ============================================================
   COMPONENT
============================================================ */

export default function Projects() {

  const {
    isAdmin,
  } = useAuth();


  /* ==========================================================
     DATA
  ========================================================== */

  const [
    items,
    setItems,
  ] = useState<Projet[]>([]);


  const [
    loading,
    setLoading,
  ] = useState(true);


  /* ==========================================================
     FORM
  ========================================================== */

  const [
    formOpen,
    setFormOpen,
  ] = useState(false);


  const [
    editing,
    setEditing,
  ] = useState<Projet | null>(
    null,
  );


  /* ==========================================================
     FILTRE STATUT
  ========================================================== */

  const [
    statutFilter,
    setStatutFilter,
  ] = useState<StatutFilter>(
    "a_preparer",
  );


  /* ==========================================================
     RECHERCHE
  ========================================================== */

  const [
    search,
    setSearch,
  ] = useState("");


  /* ==========================================================
     PAGINATION
  ========================================================== */

  const [
    currentPage,
    setCurrentPage,
  ] = useState(1);


  /* ==========================================================
     DELETE
  ========================================================== */

  const [
    deleteTarget,
    setDeleteTarget,
  ] = useState<Projet | null>(
    null,
  );


  const [
    deleting,
    setDeleting,
  ] = useState(false);


  /* ==========================================================
     NOTIFICATION
  ========================================================== */

  const [
    notification,
    setNotification,
  ] = useState<
    NotificationState | null
  >(null);


  /* ==========================================================
     LOAD PROJECTS
  ========================================================== */

  async function load(
    showLoading = true,
  ) {

    if (showLoading) {
      setLoading(true);
    }


    try {

      const response =
        await api.get(
          endpoints.projects,
        );


      setItems(
        listData<Projet>(
          response.data,
        ),
      );

    } catch (err) {

      setNotification({
        type: "error",
        message: apiError(
          err,
          "Impossible de charger les projets.",
        ),
      });

    } finally {

      if (showLoading) {
        setLoading(false);
      }
    }
  }


  /* ==========================================================
     INITIAL LOAD
  ========================================================== */

  useEffect(() => {
    void load();
  }, []);


  /* ==========================================================
     NOTIFICATION AUTO CLEAR
  ========================================================== */

  useEffect(() => {

    if (!notification) {
      return;
    }


    const timer =
      window.setTimeout(
        () => {
          setNotification(null);
        },
        4000,
      );


    return () => {
      window.clearTimeout(timer);
    };

  }, [
    notification,
  ]);


  /* ==========================================================
     CREATE
  ========================================================== */

  function openCreate() {

    setEditing(null);

    setFormOpen(true);
  }


  /* ==========================================================
     EDIT
  ========================================================== */

  function openEdit(
    project: Projet,
  ) {

    const statut =
      normalizeStatut(
        project,
      );


    if (
      statut === "termine"
    ) {

      setNotification({
        type: "warning",
        message:
          "Un projet terminé ne peut plus être modifié.",
      });

      return;
    }


    setEditing(project);

    setFormOpen(true);
  }


  /* ==========================================================
     CLOSE FORM
  ========================================================== */

  function closeForm() {

    setFormOpen(false);

    setEditing(null);
  }


  /* ==========================================================
     FORM SUCCESS
  ========================================================== */

  async function handleFormSuccess(
    message: string,
  ) {

    closeForm();

    await load(false);

    setNotification({
      type: "success",
      message,
    });
  }


  /* ==========================================================
     FORM ERROR
  ========================================================== */

  function handleFormError(
    message: string,
  ) {

    setNotification({
      type: "error",
      message,
    });
  }


  /* ==========================================================
     DELETE REQUEST
  ========================================================== */

  function requestDelete(
    project: Projet,
  ) {

    const statut =
      normalizeStatut(
        project,
      );


    if (
      statut === "termine"
    ) {

      setNotification({
        type: "warning",
        message:
          "Un projet terminé ne peut plus être supprimé.",
      });

      return;
    }


    setDeleteTarget(project);
  }


  /* ==========================================================
     CANCEL DELETE
  ========================================================== */

  function cancelDelete() {

    if (deleting) {
      return;
    }


    setDeleteTarget(null);
  }


  /* ==========================================================
     CONFIRM DELETE
  ========================================================== */

  async function confirmDelete() {

    if (
      !deleteTarget ||
      deleting
    ) {
      return;
    }


    setDeleting(true);


    try {

      await api.delete(
        `${endpoints.projects}${deleteTarget.id}/`,
      );


      const deletedName =
        deleteTarget.nom;


      setDeleteTarget(null);


      await load(false);


      setNotification({
        type: "success",
        message:
          `Le projet « ${deletedName} » a été supprimé avec succès.`,
      });

    } catch (err) {

      setDeleteTarget(null);


      setNotification({
        type: "error",
        message: apiError(
          err,
          "Impossible de supprimer le projet.",
        ),
      });

    } finally {

      setDeleting(false);
    }
  }


  /* ==========================================================
     FILTER
  ========================================================== */

  const projetsFiltres =
    useMemo(
      () => {

        const query =
          search
            .trim()
            .toLowerCase();


        return items.filter(
          (project) => {

            /* ================================================
               FILTRE STATUT
            ================================================= */

            const matchesStatus =
              normalizeStatut(
                project,
              ) === statutFilter;


            if (!matchesStatus) {
              return false;
            }


            /* ================================================
               RECHERCHE
            ================================================= */

            if (!query) {
              return true;
            }


            const projectName =
              String(
                project.nom ?? "",
              ).toLowerCase();


            const projectLocation =
              String(
                project.lieu ?? "",
              ).toLowerCase();


            return (
              projectName.includes(
                query,
              ) ||
              projectLocation.includes(
                query,
              )
            );
          },
        );

      },
      [
        items,
        statutFilter,
        search,
      ],
    );


  /* ==========================================================
     RESET PAGE
  ========================================================== */

  useEffect(() => {
    setCurrentPage(1);
  }, [
    statutFilter,
    search,
  ]);


  /* ==========================================================
     TOTAL PAGES
  ========================================================== */

  const totalPages =
    Math.max(
      1,
      Math.ceil(
        projetsFiltres.length /
          PROJECTS_PER_PAGE,
      ),
    );


  /* ==========================================================
     KEEP PAGE VALID
  ========================================================== */

  useEffect(() => {

    if (
      currentPage >
      totalPages
    ) {

      setCurrentPage(
        totalPages,
      );
    }

  }, [
    currentPage,
    totalPages,
  ]);


  /* ==========================================================
     PAGINATION
  ========================================================== */

  const projetsPage =
    useMemo(() => {

      const start =
        (currentPage - 1) *
        PROJECTS_PER_PAGE;


      return projetsFiltres.slice(
        start,
        start +
          PROJECTS_PER_PAGE,
      );

    }, [
      projetsFiltres,
      currentPage,
    ]);


  /* ==========================================================
     SECTION TITLE
  ========================================================== */

  function sectionTitle(): string {

    switch (
      statutFilter
    ) {

      case "en_cours":
        return "En cours";

      case "termine":
        return "Historique";

      case "a_preparer":
      default:
        return "À préparer";
    }
  }


  /* ==========================================================
     SECTION SUBTITLE
  ========================================================== */

  function sectionSubtitle(): string {

    switch (
      statutFilter
    ) {

      case "en_cours":
        return "Tournages actuellement en cours";

      case "termine":
        return "Projets et tournages terminés";

      case "a_preparer":
      default:
        return "Projets et tournages à venir";
    }
  }


  /* ==========================================================
     EMPTY TEXT
  ========================================================== */

  function emptyText(): string {

    if (search.trim()) {
      return "Aucun projet ne correspond à votre recherche.";
    }


    switch (
      statutFilter
    ) {

      case "en_cours":
        return "Aucun tournage en cours.";

      case "termine":
        return "Aucun projet dans l'historique.";

      case "a_preparer":
      default:
        return "Aucun projet à préparer.";
    }
  }


  /* ==========================================================
     RENDER
  ========================================================== */

  return (
    <>

      <div className="projects-page">

        {/* ====================================================
            HEADER
        ==================================================== */}

        <div className="projects-header">

          <div>

            <h1>
              Projets / Tournages
            </h1>

            <p>
              Gestion des projets/tournages
            </p>

          </div>


          {isAdmin && (

            <div className="projects-actions">

              <Button
                onClick={
                  openCreate
                }
              >

                <Plus
                  size={18}
                />

                Nouveau projet

              </Button>

            </div>

          )}

        </div>


        {/* ====================================================
            STATUS + RECHERCHE
        ==================================================== */}

        <div className="project-filter-row">

          {/* ==================================================
              STATUS FILTER
          ================================================== */}

          <div className="project-status-menu">

            <button
              type="button"
              className={
                statutFilter ===
                "a_preparer"
                  ? "active"
                  : ""
              }
              onClick={() =>
                setStatutFilter(
                  "a_preparer",
                )
              }
            >
              À préparer
            </button>


            <button
              type="button"
              className={
                statutFilter ===
                "en_cours"
                  ? "active"
                  : ""
              }
              onClick={() =>
                setStatutFilter(
                  "en_cours",
                )
              }
            >
              En cours
            </button>


            <button
              type="button"
              className={
                statutFilter ===
                "termine"
                  ? "active"
                  : ""
              }
              onClick={() =>
                setStatutFilter(
                  "termine",
                )
              }
            >
              Historique
            </button>

          </div>


          {/* ==================================================
              SEARCH
          ================================================== */}

          <div className="project-search">

            <Search
              size={17}
            />

            <input
              type="text"
              value={search}
              onChange={(
                event,
              ) =>
                setSearch(
                  event.target.value,
                )
              }
              placeholder="Rechercher un projet..."
              aria-label="Rechercher un projet"
            />


            {search && (

              <button
                type="button"
                className="project-search-clear"
                onClick={() =>
                  setSearch("")
                }
                title="Effacer la recherche"
                aria-label="Effacer la recherche"
              >

                <X
                  size={15}
                />

              </button>

            )}

          </div>

        </div>


        {/* ====================================================
            CONTENT
        ==================================================== */}

        {loading ? (

          <Loading />

        ) : projetsFiltres.length ===
          0 ? (

          <Empty
            text={
              emptyText()
            }
          />

        ) : (

          <section className="project-section">

            {/* =================================================
                TABLE
            ================================================= */}

            <div className="project-table-card">

              <div className="project-table-wrapper">

                <table className="project-table">

                  <thead>

                    <tr>

                      <th>
                        Projet
                      </th>

                      <th>
                        Date début
                      </th>

                      <th>
                        Date fin
                      </th>

                      <th>
                        Lieu
                      </th>

                      <th>
                        Statut
                      </th>

                      <th className="project-table-actions-head">
                        Actions
                      </th>

                    </tr>

                  </thead>


                  <tbody>

                    {projetsPage.map(
                      (
                        project,
                      ) => {

                        const statut =
                          normalizeStatut(
                            project,
                          );

                        const isFinished =
                          statut ===
                          "termine";


                        return (

                          <tr
                            key={
                              project.id
                            }
                            className={
                              isFinished
                                ? "project-row-finished"
                                : ""
                            }
                          >

                            {/* =================================
                                PROJET
                            ================================= */}

                            <td>

                              <div className="project-table-name">

                                <Link
                                  to={`/projets/${project.id}`}
                                  className="project-table-name-link"
                                  title="Voir le détail"
                                >

                                  <strong>
                                    {
                                      project.nom
                                    }
                                  </strong>

                                </Link>

                              </div>

                            </td>


                            {/* =================================
                                DATE DEBUT
                            ================================= */}

                            <td>

                              <span className="project-table-date">

                                {formatDate(
                                  project.date_debut,
                                )}

                              </span>

                            </td>


                            {/* =================================
                                DATE FIN
                            ================================= */}

                            <td>

                              <span className="project-table-date">

                                {formatDate(
                                  project.date_fin,
                                )}

                              </span>

                            </td>


                            {/* =================================
                                LIEU
                            ================================= */}

                            <td>

                              <span className="project-table-location">

                                {
                                  project.lieu ||
                                  "—"
                                }

                              </span>

                            </td>


                            {/* =================================
                                STATUT
                            ================================= */}

                            <td>

                              <span
                                className={`project-status project-status-${statut}`}
                              >
                                {statutLabel(
                                  statut,
                                )}
                              </span>

                            </td>


                            {/* =================================
                                ACTIONS
                            ================================= */}

                            <td>

                              <div className="project-table-actions">

                                {/* ============================
                                    VOIR
                                ============================ */}

                                <Link
                                  to={`/projets/${project.id}`}
                                  className="project-action-btn project-action-view"
                                  title="Voir le détail"
                                  aria-label={
                                    `Voir le détail de ${project.nom}`
                                  }
                                >

                                  <Eye
                                    size={16}
                                  />

                                </Link>


                                {/* ============================
                                    MODIFIER
                                ============================ */}

                                {isAdmin &&
                                  !isFinished && (

                                    <button
                                      type="button"
                                      className="project-action-btn project-action-edit"
                                      title="Modifier"
                                      aria-label={
                                        `Modifier ${project.nom}`
                                      }
                                      onClick={() =>
                                        openEdit(
                                          project,
                                        )
                                      }
                                    >

                                      <Pencil
                                        size={16}
                                      />

                                    </button>

                                  )}


                                {/* ============================
                                    SUPPRIMER
                                ============================ */}

                                {isAdmin &&
                                  !isFinished && (

                                    <button
                                      type="button"
                                      className="project-action-btn project-action-delete"
                                      title="Supprimer"
                                      aria-label={
                                        `Supprimer ${project.nom}`
                                      }
                                      onClick={() =>
                                        requestDelete(
                                          project,
                                        )
                                      }
                                    >

                                      <Trash2
                                        size={16}
                                      />

                                    </button>

                                  )}

                              </div>

                            </td>

                          </tr>

                        );
                      },
                    )}

                  </tbody>

                </table>

              </div>

            </div>


            {/* =================================================
                PAGINATION
            ================================================= */}

              <div className="projects-pagination">

                <button
                  type="button"
                  className="projects-pagination-btn"
                  disabled={
                    currentPage ===
                    1
                  }
                  onClick={() =>
                    setCurrentPage(
                      (page) =>
                        Math.max(
                          1,
                          page - 1,
                        ),
                    )
                  }
                >

                  <ChevronLeft
                    size={16}
                  />

                  <span>
                    Précédent
                  </span>

                </button>


                <span className="projects-pagination-info">

                  Page{" "}

                  {currentPage}

                  {" / "}

                  {totalPages}

                </span>


                <button
                  type="button"
                  className="projects-pagination-btn"
                  disabled={
                    currentPage ===
                    totalPages
                  }
                  onClick={() =>
                    setCurrentPage(
                      (page) =>
                        Math.min(
                          totalPages,
                          page + 1,
                        ),
                    )
                  }
                >

                  <span>
                    Suivant
                  </span>

                  <ChevronRight
                    size={16}
                  />

                </button>

              </div>


          </section>

        )}

      </div>


      {/* ======================================================
          NOTIFICATION
      ====================================================== */}

      {notification && (

        <div
          className={`projects-notification ${notification.type}`}
          role="alert"
        >

          {notification.type ===
            "success" && (

            <CheckCircle2
              size={18}
            />

          )}


          {notification.type ===
            "error" && (

            <XCircle
              size={18}
            />

          )}


          {notification.type ===
            "warning" && (

            <X
              size={18}
            />

          )}


          <span>
            {notification.message}
          </span>

        </div>

      )}


      {/* ======================================================
          CREATE / EDIT FORM
      ====================================================== */}

      <ProjetForm
        open={formOpen}
        editing={editing}
        onClose={closeForm}
        onSuccess={
          handleFormSuccess
        }
        onError={
          handleFormError
        }
      />


      {/* ======================================================
          DELETE CONFIRMATION
      ====================================================== */}

      {deleteTarget && (

        <div
          className="projects-modal-overlay projects-delete-overlay"
          onMouseDown={(
            event,
          ) => {

            if (
              event.target ===
                event.currentTarget &&
              !deleting
            ) {
              cancelDelete();
            }

          }}
        >

          <div className="projects-confirm-modal">

            <div className="confirmation">
              Message de confirmation
            </div>


            <div className="projects-confirm-content">

              <p>

                Voulez-vous
                supprimer le projet{" "}

                <strong>

                  «{" "}

                  {deleteTarget.nom}

                  {" "}

                  »

                </strong>

                ?

              </p>

            </div>


            <div className="projects-confirm-footer">

              <Button
                type="button"
                variant="secondary"
                disabled={
                  deleting
                }
                onClick={
                  cancelDelete
                }
              >
                Annuler
              </Button>


              <button
                type="button"
                className="projects-confirm-delete"
                disabled={
                  deleting
                }
                onClick={
                  confirmDelete
                }
              >

                <Trash2
                  size={16}
                />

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