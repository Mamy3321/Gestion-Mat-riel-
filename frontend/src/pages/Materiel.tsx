import {
  useEffect,
  useMemo,
  useState,
} from "react";

import {
  AlertTriangle,
  Camera,
  CheckCircle2,
  ChevronLeft,
  ChevronRight,
  Eye,
  Package,
  Pencil,
  Plus,
  Search,
  Trash2,
  X,
  Wrench,
} from "lucide-react";

import {
  api,
  endpoints,
} from "../api/api";

import type {
  Categorie,
  Materiel,
} from "../types";

import MaterielDetail from "../components/MaterielDetail";
import MaterielForm from "../components/MaterielForm";
import "../css/materiel.css";

type MaterielAccessoire = {
  id: number;
  nom: string;
  categorie?: string;
  marque?: string;
  modele?: string;
  numero_serie?: string;
  etat?: string;
};

type MaterielWithDetails = Materiel & {
  categorie_nom?: string;
  kit_parent_nom?: string | null;
  accessoires?: MaterielAccessoire[];
  photo?: string | null;
};

type NotificationType =
  | "success"
  | "error"
  | "warning";

type NotificationState = {
  message: string;
  type: NotificationType;
} | null;

const STATUS_LABELS: Record<string, string> = {
  dispo: "Disponible",
  disponible: "Disponible",
  tournage: "En tournage",
  emprunte: "Emprunté",
  maintenance: "Maintenance",
  hors_service: "Hors service",
};

const ETAT_LABELS: Record<string, string> = {
  neuf: "Neuf",
  bon: "Bon",
  use: "Usé",
  hs: "HS",
};

const PAGE_SIZE = 6;

export default function Materiels() {
  const [items, setItems] = useState<MaterielWithDetails[]>([]);
  const [categories, setCategories] = useState<Categorie[]>([]);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [search, setSearch] = useState("");
  const [statusFilter, setStatusFilter] = useState("");
  const [currentPage, setCurrentPage] = useState(1);
  const [formOpen, setFormOpen] = useState(false);
  const [editingItem, setEditingItem] = useState<MaterielWithDetails | null>(null);
  const [showView, setShowView] = useState(false);
  const [viewingItem, setViewingItem] = useState<MaterielWithDetails | null>(null);
  const [showDelete, setShowDelete] = useState(false);
  const [deletingItem, setDeletingItem] = useState<MaterielWithDetails | null>(null);
  const [error, setError] = useState("");
  const [notification, setNotification] = useState<NotificationState>(null);
  const notify = (
    message: string,
    type: NotificationType = "success",
  ) => {
    setNotification({
      message,
      type,
    });

    window.setTimeout(() => {
      setNotification(null);
    }, 3000);
  };
  const loadData = async () => {
    try {
      setLoading(true);
      setError("");

      const [
        materialsResponse,
        categoriesResponse,
      ] = await Promise.all([
        api.get(endpoints.materials, {
          params: {
            root: true,
          },
        }),

        api.get(endpoints.categories),
      ]);

      const materialsData =
        Array.isArray(materialsResponse.data)
          ? materialsResponse.data
          : materialsResponse.data?.results ?? [];

      const categoriesData =
        Array.isArray(categoriesResponse.data)
          ? categoriesResponse.data
          : categoriesResponse.data?.results ?? [];

      setItems(materialsData);
      setCategories(categoriesData);
    } catch (err: any) {
      console.error(err);

      setError(
        err?.response?.data?.detail ||
          err?.response?.data?.message ||
          "Impossible de charger les matériels.",
      );
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void loadData();
  }, []);

  /*
   * =========================================================
   * HELPERS
   * =========================================================
   */

  const getCategoryName = (
    category:
      | number
      | Categorie
      | null
      | undefined,
    categoryName?: string,
  ): string => {
    if (categoryName) {
      return categoryName;
    }

    if (
      typeof category === "object" &&
      category !== null
    ) {
      return category.nom;
    }

    if (typeof category === "number") {
      return (
        categories.find(
          (item) => item.id === category,
        )?.nom || "-"
      );
    }

    return "-";
  };

  const getStatusLabel = (
    status?: string,
  ): string => {
    if (!status) {
      return "-";
    }

    return (
      STATUS_LABELS[status] ||
      status.replaceAll("_", " ")
    );
  };

  const getEtatLabel = (
    etat?: string,
  ): string => {
    if (!etat) {
      return "-";
    }

    return ETAT_LABELS[etat] || etat;
  };

  const getErrorMessage = (
    err: any,
  ): string => {
    const data = err?.response?.data;

    if (!data) {
      return "Une erreur est survenue.";
    }

    if (typeof data === "string") {
      return data;
    }

    if (data.detail) {
      return data.detail;
    }

    const firstValue =
      Object.values(data)[0];

    if (Array.isArray(firstValue)) {
      return String(firstValue[0]);
    }

    if (typeof firstValue === "string") {
      return firstValue;
    }

    return "Une erreur est survenue.";
  };

  const getStatusClass = (
    status?: string,
  ): string => {
    switch (status) {
      case "dispo":
      case "disponible":
        return "disponible";

      case "tournage":
        return "tournage";

      case "emprunte":
        return "emprunte";

      case "maintenance":
        return "maintenance";

      case "hors_service":
        return "hors_service";

      default:
        return "";
    }
  };

  const getEtatClass = (
    etat?: string,
  ): string => {
    switch (etat) {
      case "neuf":
        return "neuf";

      case "bon":
        return "bon";

      case "use":
        return "use";

      case "hs":
        return "hs";

      default:
        return "";
    }
  };

  /*
   * =========================================================
   * STATUS COUNTS
   * =========================================================
   */

  const statusCounts = useMemo(() => {
    return {
      total: items.length,

      dispo: items.filter(
        (item) =>
          item.statut === "dispo" ||
          item.statut === "disponible",
      ).length,

      tournage: items.filter(
        (item) =>
          item.statut === "tournage",
      ).length,

      maintenance: items.filter(
        (item) =>
          item.statut === "maintenance",
      ).length,

      hors_service: items.filter(
        (item) =>
          item.statut === "hors_service",
      ).length,
    };
  }, [items]);

  /*
   * =========================================================
   * FILTERING
   * =========================================================
   */

  const filteredItems = useMemo(() => {
    const query =
      search.trim().toLowerCase();

    return items.filter((item) => {
      const matchesSearch =
        !query ||
        item.nom
          ?.toLowerCase()
          .includes(query) ||
        item.marque
          ?.toLowerCase()
          .includes(query) ||
        item.modele
          ?.toLowerCase()
          .includes(query) ||
        item.numero_serie
          ?.toLowerCase()
          .includes(query) ||
        item.qr_code
          ?.toLowerCase()
          .includes(query);

      const matchesStatus =
        !statusFilter ||
        item.statut === statusFilter ||
        (statusFilter === "dispo" &&
          item.statut === "disponible");

      return (
        matchesSearch &&
        matchesStatus
      );
    });
  }, [
    items,
    search,
    statusFilter,
  ]);

  /*
   * =========================================================
   * PAGINATION
   * =========================================================
   */

  const totalPages = Math.max(
    1,
    Math.ceil(
      filteredItems.length /
        PAGE_SIZE,
    ),
  );

  const safePage = Math.min(
    currentPage,
    totalPages,
  );

  const paginatedItems = useMemo(() => {
    const start =
      (safePage - 1) * PAGE_SIZE;

    return filteredItems.slice(
      start,
      start + PAGE_SIZE,
    );
  }, [
    filteredItems,
    safePage,
  ]);

  useEffect(() => {
    setCurrentPage(1);
  }, [
    search,
    statusFilter,
  ]);

  /*
   * =========================================================
   * FORM
   * =========================================================
   */

  const openCreate = () => {
    setEditingItem(null);
    setError("");
    setFormOpen(true);
  };

  const openEdit = (
    item: MaterielWithDetails,
  ) => {
    setEditingItem(item);
    setError("");
    setFormOpen(true);
  };

  const closeForm = () => {
    if (saving) {
      return;
    }

    setFormOpen(false);
    setEditingItem(null);
    setError("");
  };

  const handleFormSuccess = (
    message: string,
  ) => {
    notify(message, "success");
    void loadData();
  };

  const handleFormError = (
    message: string,
  ) => {
    notify(message, "error");
  };

  /*
   * =========================================================
   * VIEW
   * =========================================================
   */

  const openView = (
    item: MaterielWithDetails,
  ) => {
    setError("");
    setViewingItem(item);
    setShowView(true);
  };

  const closeView = () => {
    setShowView(false);
    setViewingItem(null);
  };

  /*
   * =========================================================
   * DELETE
   * =========================================================
   */

  const openDelete = (
    item: MaterielWithDetails,
  ) => {
    setDeletingItem(item);
    setShowDelete(true);
  };

  const closeDelete = () => {
    if (saving) {
      return;
    }

    setShowDelete(false);
    setDeletingItem(null);
  };

  const confirmDelete = async () => {
    if (!deletingItem) {
      return;
    }

    try {
      setSaving(true);

      await api.delete(
        `${endpoints.materials}${deletingItem.id}/`,
      );

      notify(
        "Matériel supprimé avec succès.",
        "success",
      );

      closeDelete();

      await loadData();
    } catch (err: any) {
      console.error(err);

      const message =
        getErrorMessage(err);

      setError(message);

      notify(
        message,
        "error",
      );
    } finally {
      setSaving(false);
    }
  };

  /*
   * =========================================================
   * CLEAR FILTERS
   * =========================================================
   */

  const clearFilters = () => {
    setSearch("");
    setStatusFilter("");
    setCurrentPage(1);
  };

  /*
   * =========================================================
   * RENDER
   * =========================================================
   */

  return (
    <div className="inventory-page">

      {/* =====================================================
          HEADER
      ===================================================== */}

      <div className="inventory-header">
        <div>
          <h1>Matériel</h1>

          <p>
            Gestion et suivi du
            matériel audiovisuel
          </p>
        </div>

        <div className="inventory-actions">
          <button
            type="button"
            className="btn btn-primary"
            onClick={openCreate}
          >
            <Plus size={17} />
            Ajouter un matériel
          </button>
        </div>
      </div>

      {/* =====================================================
          STATUS + RECHERCHE
          IMPORTANT :
          La recherche est maintenant dans la même ligne.
      ===================================================== */}

      <div className="inventory-status-row">

        {/* ===================================================
            TOTAL
        =================================================== */}

        <button
          type="button"
          className={`inventory-status-card ${
            statusFilter === ""
              ? "active"
              : ""
          }`}
          onClick={() => {
            setStatusFilter("");
            setCurrentPage(1);
          }}
        >
          <div className="inventory-status-icon total">
            <Package size={19} />
          </div>

          <div className="inventory-status-info">
            <strong>
              {statusCounts.total}
            </strong>

            <span>
              Total
            </span>
          </div>
        </button>

        {/* ===================================================
            DISPONIBLE
        =================================================== */}

        <button
          type="button"
          className={`inventory-status-card ${
            statusFilter === "dispo"
              ? "active"
              : ""
          }`}
          onClick={() => {
            setStatusFilter("dispo");
            setCurrentPage(1);
          }}
        >
          <div className="inventory-status-icon disponible">
            <CheckCircle2 size={19} />
          </div>

          <div className="inventory-status-info">
            <strong>
              {statusCounts.dispo}
            </strong>

            <span>
              Disponible
            </span>
          </div>
        </button>

        {/* ===================================================
            TOURNAGE
        =================================================== */}

        <button
          type="button"
          className={`inventory-status-card ${
            statusFilter === "tournage"
              ? "active"
              : ""
          }`}
          onClick={() => {
            setStatusFilter("tournage");
            setCurrentPage(1);
          }}
        >
          <div className="inventory-status-icon tournage">
            <Camera size={19} />
          </div>

          <div className="inventory-status-info">
            <strong>
              {statusCounts.tournage}
            </strong>

            <span>
              En tournage
            </span>
          </div>
        </button>

        {/* ===================================================
            MAINTENANCE
        =================================================== */}

        <button
          type="button"
          className={`inventory-status-card ${
            statusFilter === "maintenance"
              ? "active"
              : ""
          }`}
          onClick={() => {
            setStatusFilter(
              "maintenance",
            );
            setCurrentPage(1);
          }}
        >
          <div className="inventory-status-icon maintenance">
            <Wrench size={19} />
          </div>

          <div className="inventory-status-info">
            <strong>
              {statusCounts.maintenance}
            </strong>

            <span>
              Maintenance
            </span>
          </div>
        </button>

        {/* ===================================================
            HORS SERVICE
        =================================================== */}

        <button
          type="button"
          className={`inventory-status-card ${
            statusFilter === "hors_service"
              ? "active"
              : ""
          }`}
          onClick={() => {
            setStatusFilter(
              "hors_service",
            );
            setCurrentPage(1);
          }}
        >
          <div className="inventory-status-icon hors-service">
            <AlertTriangle size={19} />
          </div>

          <div className="inventory-status-info">
            <strong>
              {statusCounts.hors_service}
            </strong>

            <span>
              Hors service
            </span>
          </div>
        </button>

        {/* ===================================================
            RECHERCHE
        =================================================== */}

        <div className="inventory-filters">
          <div className="inventory-search">
            <Search size={17} />

            <input
              type="text"
              value={search}
              onChange={(event) =>
                setSearch(
                  event.target.value,
                )
              }
              placeholder="Rechercher un matériel..."
            />
          </div>
        </div>
      </div>

      {/* =====================================================
          ERROR
      ===================================================== */}

      {error && (
        <div className="error-box">
          {error}
        </div>
      )}

      {/* =====================================================
          RESET FILTERS
      ===================================================== */}

      {(search || statusFilter) && (
        <div className="inventory-toolbar">
          <div />

          <button
            type="button"
            className="inventory-clear-filter"
            onClick={clearFilters}
          >
            Réinitialiser les filtres
          </button>
        </div>
      )}

      {/* =====================================================
          TABLE
      ===================================================== */}

      <div className="table-card">
        {loading ? (
          <div className="inventory-empty">
            <div className="inventory-empty-icon">
              <Package size={22} />
            </div>

            <h3>
              Chargement...
            </h3>

            <p>
              Récupération des
              matériels en cours.
            </p>
          </div>
        ) : paginatedItems.length === 0 ? (
          <div className="inventory-empty">
            <div className="inventory-empty-icon">
              <Package size={22} />
            </div>

            <h3>
              Aucun matériel
            </h3>

            <p>
              Aucun matériel ne
              correspond aux critères.
            </p>
          </div>
        ) : (
          <table>
            <thead>
              <tr>
                <th>Matériel</th>
                <th>Catégorie</th>
                <th>
                  Marque / Modèle
                </th>
                <th>N° série</th>
                <th>État</th>
                <th>Statut</th>
                <th>Actions</th>
              </tr>
            </thead>

            <tbody>
              {paginatedItems.map(
                (item) => (
                  <tr key={item.id}>
                    <td>
                      <strong>
                        {item.nom}
                      </strong>

                      {item.kit_parent_nom && (
                        <small>
                          Équipement de kit
                        </small>
                      )}
                    </td>

                    <td>
                      {getCategoryName(
                        item.categorie,
                        item.categorie_nom,
                      )}
                    </td>

                    <td>
                      {item.marque ||
                      item.modele ? (
                        <>
                          {item.marque ||
                            "-"}

                          {item.modele
                            ? ` / ${item.modele}`
                            : ""}
                        </>
                      ) : (
                        "-"
                      )}
                    </td>

                    <td>
                      {item.numero_serie ||
                        "-"}
                    </td>


                    <td>
                      <span
                        className={`${getEtatClass(
                          item.etat,
                        )}`}
                      >
                        {getEtatLabel(
                          item.etat,
                        )}
                      </span>
                    </td>

                    <td>
                      <span
                        className={` ${getStatusClass(
                          item.statut,
                        )}`}
                      >
                        {getStatusLabel(
                          item.statut,
                        )}
                      </span>
                    </td>

                    <td>
                      <div className="inventory-row-actions">

                        <button
                          type="button"
                          className="inventory-icon-btn action-view"
                          onClick={() =>
                            openView(item)
                          }
                          title="Voir"
                          aria-label={`Voir ${item.nom}`}
                        >
                          <Eye size={17} />
                        </button>

                        <button
                          type="button"
                          className="inventory-icon-btn"
                          onClick={() =>
                            openEdit(item)
                          }
                          title="Modifier"
                          aria-label={`Modifier ${item.nom}`}
                        >
                          <Pencil size={17} />
                        </button>

                        <button
                          type="button"
                          className="inventory-icon-btn danger"
                          onClick={() =>
                            openDelete(item)
                          }
                          title="Supprimer"
                          aria-label={`Supprimer ${item.nom}`}
                        >
                          <Trash2 size={17} />
                        </button>

                      </div>
                    </td>
                  </tr>
                ),
              )}
            </tbody>
          </table>
        )}

        {/* ===================================================
            PAGINATION
        =================================================== */}

        {!loading &&
          filteredItems.length >
            PAGE_SIZE && (
            <div className="inventory-pagination">

              <button
                type="button"
                className="inventory-pagination-button"
                disabled={safePage <= 1}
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
                <ChevronLeft size={16} />
                Précédent
              </button>

              <div className="inventory-pagination-info">
                Page {safePage} /{" "}
                {totalPages}
              </div>

              <button
                type="button"
                className="inventory-pagination-button"
                disabled={
                  safePage >=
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
                Suivant
                <ChevronRight size={16} />
              </button>

            </div>
          )}
      </div>

      {/* =====================================================
          FORMULAIRE
      ===================================================== */}

      <MaterielForm
        open={formOpen}
        editing={editingItem}
        categories={categories}
        onClose={closeForm}
        onSuccess={handleFormSuccess}
        onError={handleFormError}
      />

      {/* =====================================================
          DETAIL
      ===================================================== */}

      <MaterielDetail
        open={showView}
        item={viewingItem}
        categories={categories}
        onClose={closeView}
      />

      {/* =====================================================
          DELETE MODAL
      ===================================================== */}

      {showDelete &&
        deletingItem && (
          <div className="modal-backdrop">

            <div
              className="modal modal-delete"
              role="dialog"
              aria-modal="true"
              aria-labelledby="delete-material-title"
            >

              <div className="delete-icon">
                <Trash2 size={23} />
              </div>

              <div className="modal-head">
                <div>

                  <h2 id="delete-material-title">
                    Supprimer le
                    matériel ?
                  </h2>

                  <p>
                    Cette action
                    supprimera
                    définitivement
                    <strong>
                      {" "}
                      {deletingItem.nom}
                    </strong>
                    .
                  </p>

                </div>

                <button
                  type="button"
                  className="icon-btn"
                  onClick={closeDelete}
                  disabled={saving}
                  aria-label="Fermer"
                >
                  <X size={19} />
                </button>

              </div>

              <div className="delete-warning">
                <AlertTriangle size={17} />

                <span>
                  Cette action est
                  irréversible.
                </span>
              </div>

              <div className="modal-actions">

                <button
                  type="button"
                  className="btn btn-secondary"
                  onClick={closeDelete}
                  disabled={saving}
                >
                  Annuler
                </button>

                <button
                  type="button"
                  className="btn btn-danger"
                  onClick={() =>
                    void confirmDelete()
                  }
                  disabled={saving}
                >
                  {saving
                    ? "Suppression..."
                    : "Supprimer"}
                </button>

              </div>

            </div>

          </div>
        )}

      {/* =====================================================
          NOTIFICATION
      ===================================================== */}

      {notification && (
        <div
          className={`inventory-notification ${notification.type}`}
        >
          <span>
            {notification.message}
          </span>
        </div>
      )}

    </div>
  );
}