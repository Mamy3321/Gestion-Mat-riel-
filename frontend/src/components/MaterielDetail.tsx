import {
  useEffect,
  useState,
} from "react";

import {
  ChevronLeft,
  ChevronRight,
  Image as ImageIcon,
  Package,
  QrCode,
  X,
} from "lucide-react";

import { QRCodeSVG } from "qrcode.react";

import {
  api,
  API_ORIGIN,
  endpoints,
} from "../api/api";

import type {
  Categorie,
  Materiel,
} from "../types";

import "../css/MaterielDetail.css";

type MaterielAccessoire = {
  id: number;
  nom: string;
  categorie?: string | number;
  categorie_nom?: string;
  marque?: string;
  modele?: string;
  numero_serie?: string;
  qr_code?: string;
  etat?: string;
  photo?: string | null;
};

type MaterielWithDetails = Materiel & {
  categorie_nom?: string;
  kit_parent_nom?: string | null;
  accessoires?: MaterielAccessoire[];
  photo?: string | null;
};

type MaterielDetailProps = {
  open: boolean;
  item: MaterielWithDetails | null;
  categories?: Categorie[];
  onClose: () => void;
};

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

function getCategoryName(
  category:
    | number
    | Categorie
    | null
    | undefined,
  categoryName?: string,
  categories: Categorie[] = [],
): string {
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
        (categoryItem) =>
          categoryItem.id === category,
      )?.nom || "-"
    );
  }

  return "-";
}

function getStatusLabel(
  status?: string,
): string {
  if (!status) {
    return "-";
  }

  return (
    STATUS_LABELS[status] ||
    status.replaceAll("_", " ")
  );
}

function getEtatLabel(
  etat?: string,
): string {
  if (!etat) {
    return "-";
  }

  return ETAT_LABELS[etat] || etat;
}

function getStatusClass(
  status?: string,
): string {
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
}

function getEtatClass(
  etat?: string,
): string {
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
}

/*
 * =========================================================
 * PHOTO URL
 * =========================================================
 */

function getPhotoUrl(
  photo?: string | null,
): string | null {
  if (!photo) {
    return null;
  }

  const value = String(photo).trim();

  if (!value) {
    return null;
  }

  if (
    value.startsWith("http://") ||
    value.startsWith("https://")
  ) {
    return value;
  }

  if (value.startsWith("/")) {
    return `${API_ORIGIN}${value}`;
  }

  return `${API_ORIGIN}/${value}`;
}

export default function MaterielDetail({
  open,
  item,
  categories = [],
  onClose,
}: MaterielDetailProps) {
  const [viewingItem, setViewingItem] =
    useState<MaterielWithDetails | null>(
      item,
    );

  const [loading, setLoading] =
    useState(false);

  const [error, setError] =
    useState("");

  const [photoError, setPhotoError] =
    useState(false);

  /*
   * =========================================================
   * ÉQUIPEMENTS — MODAL + PAGINATION
   * =========================================================
   */

  const [
    equipmentsOpen,
    setEquipmentsOpen,
  ] = useState(false);

  const [
    equipmentPage,
    setEquipmentPage,
  ] = useState(1);

  const equipmentPageSize = 1;

  /*
   * =========================================================
   * LOAD DETAIL
   * =========================================================
   */

  useEffect(() => {
    if (!open || !item) {
      return;
    }

    let cancelled = false;

    setViewingItem(item);
    setPhotoError(false);
    setError("");
    setEquipmentsOpen(false);
    setEquipmentPage(1);

    const loadDetail = async () => {
      try {
        setLoading(true);

        const [
          detailResponse,
          childrenResponse,
        ] = await Promise.all([
          api.get(
            `${endpoints.materials}${item.id}/`,
          ),

          api.get(
            endpoints.materials,
            {
              params: {
                kit_parent: item.id,
              },
            },
          ),
        ]);

        if (cancelled) {
          return;
        }

        const detailData =
          detailResponse.data;

        const childrenData =
          Array.isArray(
            childrenResponse.data,
          )
            ? childrenResponse.data
            : childrenResponse.data
                ?.results ?? [];

        setViewingItem({
          ...item,
          ...detailData,
          accessoires:
            childrenData,
        });

        setPhotoError(false);
      } catch (err) {
        console.error(
          "Erreur chargement détail matériel:",
          err,
        );

        if (cancelled) {
          return;
        }

        setViewingItem(item);

        setError(
          "Impossible de charger tous les détails du matériel.",
        );
      } finally {
        if (!cancelled) {
          setLoading(false);
        }
      }
    };

    void loadDetail();

    return () => {
      cancelled = true;
    };
  }, [open, item]);

  /*
   * =========================================================
   * RESET WHEN CLOSED
   * =========================================================
   */

  useEffect(() => {
    if (!open) {
      setLoading(false);
      setError("");
      setPhotoError(false);
      setEquipmentsOpen(false);
      setEquipmentPage(1);
    }
  }, [open]);

  /*
   * =========================================================
   * NO MODAL
   * =========================================================
   */

  if (!open || !item) {
    return null;
  }

  const currentItem =
    viewingItem || item;

  const photoUrl =
    getPhotoUrl(currentItem.photo);

  const qrValue =
    currentItem.qr_code?.trim() || "";

  const accessoires =
    currentItem.accessoires ?? [];

  /*
   * =========================================================
   * PAGINATION ÉQUIPEMENTS
   * =========================================================
   */

  const totalEquipmentPages = Math.max(
    1,
    Math.ceil(
      accessoires.length /
        equipmentPageSize,
    ),
  );

  const safeEquipmentPage = Math.min(
    equipmentPage,
    totalEquipmentPages,
  );

  const equipmentStartIndex =
    (safeEquipmentPage - 1) *
    equipmentPageSize;

  const currentEquipment =
    accessoires[
      equipmentStartIndex
    ];

  const equipmentPhotoUrl =
    getPhotoUrl(
      currentEquipment?.photo,
    );

  /*
   * =========================================================
   * RENDER
   * =========================================================
   */

  return (
    <div
      className="modal-backdrop"
      onMouseDown={(event) => {
        if (
          event.target ===
          event.currentTarget
        ) {
          onClose();
        }
      }}
    >
      <div
        className="modal modal-view"
        role="dialog"
        aria-modal="true"
        aria-labelledby="materiel-detail-title"
      >
        {/* =====================================================
            HEADER
        ===================================================== */}

        <div className="modal-head">
          <div>
            <h2 id="materiel-detail-title" style={{marginBottom: "-10px"}}>
              {currentItem.nom}
            </h2>

            <p>
              Informations détaillées du
              matériel
            </p>
          </div>

          <button
            type="button"
            className="icon-btn"
            onClick={onClose}
            aria-label="Fermer"
          >
            <X size={19} />
          </button>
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
            LOADING
        ===================================================== */}

        {loading && (
          <div
            style={{
              marginBottom: "16px",
              fontSize: "13px",
              opacity: 0.7,
            }}
          >
            Chargement des détails...
          </div>
        )}

        {/* =====================================================
            PHOTO + QR CODE
        ===================================================== */}

        <div
          style={{
            display: "grid",
            gridTemplateColumns:
              "minmax(0, 1fr) 240px",
            gap: "20px",
            marginBottom: "24px",
          }}
        >
          {/* ===================================================
              PHOTO
          =================================================== */}

          <div
            style={{
              minWidth: 0,
            }}
          >
            <div
              style={{
                marginBottom: "8px",
                fontSize: "13px",
                fontWeight: 600,
                display: "flex",
                alignItems: "center",
                gap: "6px",
              }}
            >
              <ImageIcon size={16} />
              Photo
            </div>

            <div
              style={{
                width: "100%",
                minHeight: "240px",
                borderRadius: "12px",
                overflow: "hidden",
                border:
                  "1px solid var(--border-color, #73788d)",
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
                background: "transparent",
              }}
            >
              {photoUrl &&
              !photoError ? (
                <img
                  src={photoUrl}
                  alt={`Photo de ${currentItem.nom}`}
                  style={{
                    width: "100%",
                    maxHeight: "340px",
                    minHeight: "240px",
                    objectFit: "contain",
                    display: "block",
                  }}
                  onError={() => {
                    setPhotoError(true);
                  }}
                />
              ) : (
                <div
                  style={{
                    display: "flex",
                    flexDirection:
                      "column",
                    alignItems:
                      "center",
                    justifyContent:
                      "center",
                    gap: "8px",
                    padding: "30px",
                    opacity: 0.55,
                    textAlign: "center",
                  }}
                >
                  <ImageIcon size={36} />

                  <span>
                    {photoUrl
                      ? "Photo introuvable"
                      : "Aucune photo"}
                  </span>

                  {photoUrl && (
                    <small
                      style={{
                        maxWidth:
                          "100%",
                        overflowWrap:
                          "anywhere",
                        fontSize: "11px",
                      }}
                    >
                      {photoUrl}
                    </small>
                  )}
                </div>
              )}
            </div>
          </div>

          {/* ===================================================
              QR CODE
          =================================================== */}

          <div
            style={{
              minWidth: 0,
            }}
          >
            <div
              style={{
                marginBottom: "8px",
                fontSize: "13px",
                fontWeight: 600,
                display: "flex",
                alignItems: "center",
                gap: "6px",
              }}
            >
              <QrCode size={16} />
              QR Code
            </div>

            <div
              style={{
                minHeight: "240px",
                borderRadius: "12px",
                border:
                  "1px solid var(--border-color, #73788d)",
                background:
                  "var(--surface-secondary, transparent)",
                display: "flex",
                flexDirection:
                  "column",
                alignItems: "center",
                justifyContent:
                  "center",
                padding: "16px",
                boxSizing: "border-box",
              }}
            >
              {qrValue ? (
                <>
                  <div
                    style={{
                      width: "190px",
                      height: "190px",
                      display: "flex",
                      alignItems:
                        "center",
                      justifyContent:
                        "center",
                      background:
                        "#ffffff",
                      padding: "10px",
                      borderRadius:
                        "10px",
                      boxSizing:
                        "border-box",
                    }}
                  >
                    <QRCodeSVG
                      value={qrValue}
                      size={170}
                      level="M"
                      includeMargin={
                        false
                      }
                    />
                  </div>

                  <strong
                    style={{
                      marginTop: "10px",
                      fontSize: "12px",
                      textAlign:
                        "center",
                      wordBreak:
                        "break-word",
                    }}
                  >
                    {qrValue}
                  </strong>
                </>
              ) : (
                <div
                  style={{
                    display: "flex",
                    flexDirection:
                      "column",
                    alignItems:
                      "center",
                    gap: "8px",
                    opacity: 0.55,
                  }}
                >
                  <QrCode size={36} />

                  <span>
                    Aucun QR Code
                  </span>
                </div>
              )}
            </div>
          </div>
        </div>

        {/* =====================================================
            INFORMATIONS
        ===================================================== */}

        <div className="detail-grid">
          <div className="detail-item">
            <span>Nom</span>

            <strong>
              {currentItem.nom || "-"}
            </strong>
          </div>

          <div className="detail-item">
            <span>Catégorie</span>

            <strong>
              {getCategoryName(
                currentItem.categorie,
                currentItem.categorie_nom,
                categories,
              )}
            </strong>
          </div>

          <div className="detail-item">
            <span>Marque</span>

            <strong>
              {currentItem.marque || "-"}
            </strong>
          </div>

          <div className="detail-item">
            <span>Modèle</span>

            <strong>
              {currentItem.modele || "-"}
            </strong>
          </div>

          <div className="detail-item">
            <span>
              Numéro de série
            </span>

            <strong>
              {currentItem.numero_serie ||
                "-"}
            </strong>
          </div>

          <div className="detail-item">
            <span>
              Identifiant QR
            </span>

            <strong>
              {currentItem.qr_code ||
                "-"}
            </strong>
          </div>

          <div className="detail-item">
            <span>
              État
            </span>

            <strong>
              {getEtatLabel(
                currentItem.etat,
              )}
            </strong>
          </div>

          <div className="detail-item">
            <span>
              Statut
            </span>

            <strong>
              {getStatusLabel(
                currentItem.statut,
              )}
            </strong>
          </div>

        </div>

        {/* =====================================================
            EQUIPEMENTS DU KIT
        ===================================================== */}

        <div className="kit-section">
          <div className="kit-section-head">
            <div>
              <h3>
                Équipements du kit
              </h3>

              <p>
                {accessoires.length > 0
                  ? `${accessoires.length} équipement${
                      accessoires.length > 1
                        ? "s"
                        : ""
                    } associé${
                      accessoires.length > 1
                        ? "s"
                        : ""
                    } à ce matériel.`
                  : "Aucun équipement associé à ce matériel."}
              </p>
            </div>

            {accessoires.length > 0 && (
              <button
                type="button"
                className="kit-view-all-btn"
                onClick={() => {
                  setEquipmentPage(1);
                  setEquipmentsOpen(true);
                }}
              >
                <Package size={15} />

                Voir tous les équipements
              </button>
            )}
          </div>

          {accessoires.length === 0 && (
            <div className="kit-empty">
              Aucun équipement associé
              à ce kit.
            </div>
          )}
        </div>

        {/* =====================================================
            MODAL — TOUS LES ÉQUIPEMENTS
        ===================================================== */}

        {equipmentsOpen &&
        currentEquipment && (
          <div
            className="equipment-modal-overlay"
            onMouseDown={(event) => {
              if (
                event.target ===
                event.currentTarget
              ) {
                setEquipmentsOpen(false);
              }
            }}
          >
            <div
              className="equipment-modal"
              role="dialog"
              aria-modal="true"
              aria-labelledby="equipment-modal-title" style={{marginTop: "120px", marginBottom: "100px"}}
            >
              {/* ===============================================
                  HEADER
              =============================================== */}

              <div className="equipment-modal-head">
                <div>
                  <h3 id="equipment-modal-title">
                    Équipements du kit
                  </h3>

                  <p>
                    {accessoires.length} équipement
                    {accessoires.length > 1
                      ? "s"
                      : ""}{" "}
                    associé
                    {accessoires.length > 1
                      ? "s"
                      : ""}{" "}
                    à {currentItem.nom}
                  </p>
                </div>

                <button
                  type="button"
                  className="icon-btn"
                  onClick={() => {
                    setEquipmentsOpen(
                      false,
                    );
                  }}
                  aria-label="Fermer"
                >
                  <X size={18} />
                </button>
              </div>

              {/* ===============================================
                  EQUIPMENT CARD
              =============================================== */}

              <div className="equipment-detail-card">

                <div className="equipment-detail-main">
                  <h4>
                    {currentEquipment.nom ||
                      "-"}
                  </h4>

                  <div className="equipment-detail-grid">
                    <div className="equipment-detail-item">
                      <span>
                        Catégorie
                      </span>

                      <strong>
                        {
                          currentEquipment.categorie_nom ||
                          "-"
                        }
                      </strong>
                    </div>

                    <div className="equipment-detail-item">
                      <span>
                        Marque
                      </span>

                      <strong>
                        {
                          currentEquipment.marque ||
                          "-"
                        }
                      </strong>
                    </div>

                    <div className="equipment-detail-item">
                      <span>
                        Modèle
                      </span>

                      <strong>
                        {
                          currentEquipment.modele ||
                          "-"
                        }
                      </strong>
                    </div>

                    <div className="equipment-detail-item">
                      <span>
                        Numéro de série
                      </span>

                      <strong>
                        {
                          currentEquipment.numero_serie ||
                          "-"
                        }
                      </strong>
                    </div>

                    <div className="equipment-detail-item">
                      <span>
                        Identifiant QR
                      </span>

                      <strong className="equipment-qr-text">
                        {currentEquipment.qr_code ||
                          "-"}
                      </strong>
                    </div>

                    <div className="equipment-detail-item">
                      <span>
                        État
                      </span>

                      <strong className="equipment-qr-text">
                        {getEtatLabel(
                          currentEquipment.etat,
                        )}
                      </strong>
                    </div>
                  </div>

                  {/* =============================================
                      PHOTO + QR CODE ÉQUIPEMENT
                  ============================================= */}

                  <div className="equipment-media-row">
                    {/* =========================================
                        PHOTO ÉQUIPEMENT
                    ========================================= */}

                    <div className="equipment-photo-box">
                      <div className="equipment-media-title">
                        <ImageIcon size={16} />

                        <span>
                          Photo
                        </span>
                      </div>

                      <div className="equipment-photo-content">
                        {equipmentPhotoUrl ? (
                          <img
                            src={
                              equipmentPhotoUrl
                            }
                            alt={`Photo de ${currentEquipment.nom}`}
                            className="equipment-photo-image"
                            onError={(
                              event,
                            ) => {
                              event.currentTarget.style.display =
                                "none";

                              const parent =
                                event.currentTarget
                                  .parentElement;

                              if (
                                parent &&
                                !parent.querySelector(
                                  ".equipment-no-photo",
                                )
                              ) {
                                const fallback =
                                  document.createElement(
                                    "div",
                                  );

                                fallback.className =
                                  "equipment-no-photo";

                                fallback.innerHTML =
                                  `
                                    <svg
                                      width="30"
                                      height="30"
                                      viewBox="0 0 24 24"
                                      fill="none"
                                      stroke="currentColor"
                                      stroke-width="2"
                                      stroke-linecap="round"
                                      stroke-linejoin="round"
                                    >
                                      <rect
                                        x="3"
                                        y="3"
                                        width="18"
                                        height="18"
                                        rx="2"
                                        ry="2"
                                      ></rect>
                                      <circle
                                        cx="8.5"
                                        cy="8.5"
                                        r="1.5"
                                      ></circle>
                                      <polyline
                                        points="21 15 16 10 5 21"
                                      ></polyline>
                                    </svg>
                                    <span>Photo introuvable</span>
                                  `;

                                parent.appendChild(
                                  fallback,
                                );
                              }
                            }}
                          />
                        ) : (
                          <div className="equipment-no-photo">
                            <ImageIcon
                              size={30}
                            />

                            <span>
                              Aucune photo
                            </span>
                          </div>
                        )}
                      </div>
                    </div>

                    {/* =========================================
                        QR CODE ÉQUIPEMENT
                    ========================================= */}

                    <div className="equipment-qr-box">
                      <div className="equipment-media-title">
                        <QrCode size={16} />

                        <span>
                          QR Code
                        </span>
                      </div>

                      {currentEquipment.qr_code ? (
                        <div className="equipment-qr-content">
                          <div className="equipment-qr-image">
                            <QRCodeSVG
                              value={
                                currentEquipment.qr_code
                              }
                              size={150}
                              level="M"
                              includeMargin={
                                false
                              }
                            />
                          </div>

                          <strong>
                            {
                              currentEquipment.qr_code
                            }
                          </strong>
                        </div>
                      ) : (
                        <div className="equipment-no-qr">
                          <QrCode
                            size={30}
                          />

                          <span>
                            Aucun QR Code
                          </span>
                        </div>
                      )}
                    </div>
                  </div>
                </div>
              </div>

              {/* ===============================================
                  PAGINATION
              =============================================== */}

              {totalEquipmentPages >
                1 && (
                <div className="equipment-pagination">
                  <button
                    type="button"
                    className="equipment-pagination-btn"
                    disabled={
                      safeEquipmentPage <=
                      1
                    }
                    onClick={() => {
                      setEquipmentPage(
                        (previous) =>
                          Math.max(
                            1,
                            previous - 1,
                          ),
                      );
                    }}
                  >
                    <ChevronLeft
                      size={16}
                    />

                    Précédent
                  </button>

                  <span className="equipment-pagination-info">
                    Page{" "}
                    <strong>
                      {safeEquipmentPage}
                    </strong>{" "}
                    /{" "}
                    <strong>
                      {totalEquipmentPages}
                    </strong>
                  </span>

                  <button
                    type="button"
                    className="equipment-pagination-btn"
                    disabled={
                      safeEquipmentPage >=
                      totalEquipmentPages
                    }
                    onClick={() => {
                      setEquipmentPage(
                        (previous) =>
                          Math.min(
                            totalEquipmentPages,
                            previous + 1,
                          ),
                      );
                    }}
                  >
                    Suivant

                    <ChevronRight
                      size={16}
                    />
                  </button>
                </div>
              )}

            </div>
          </div>
        )}

        {/* =====================================================
            FOOTER
        ===================================================== */}

        <div className="modal-actions">
          <button
            type="button"
            className="btn btn-secondary"
            onClick={onClose}
          >
            Fermer
          </button>
        </div>
      </div>
    </div>
  );
} 