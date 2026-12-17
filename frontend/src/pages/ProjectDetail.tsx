import {
  type FormEvent,
  useEffect,
  useMemo,
  useState,
} from "react";

import {
  ArrowLeft,
  Check,
  FileDown,
  LogIn,
  LogOut,
  PackagePlus,
  Trash2,
} from "lucide-react";

import {
  Link,
  useNavigate,
  useParams,
} from "react-router-dom";

import "../css/project-detail.css";

import api, {
  apiError,
  endpoints,
  listData,
} from "../api/api";

import type {
  Materiel,
  Projet,
} from "../types";

import {
  Button,
  Empty,
  Loading,
} from "../components/UI";

import { useAuth } from "../auth/AuthContext";

/* =========================================================
   TYPES
========================================================= */

interface ReservationProjet {
  id: number;

  materiel?:
    | number
    | Materiel;

  materiel_nom?: string;

  materiel_qr?: string;

  materiel_statut?: string;

  projet?:
    | number
    | Projet;

  projet_nom?: string;

  projet_statut?: string;

  utilisateur?: number;

  utilisateur_nom?: string;

  date_sortie_prevue?: string;

  date_retour_prevue?: string;

  date_sortie_reelle?:
    | string
    | null;

  date_retour_reelle?:
    | string
    | null;

  statut?: string;

  statut_label?: string;

  notes?: string;
}

type ProjetDetail = Projet & {
  reservations?: ReservationProjet[];

  materiels?: Materiel[];

  nb_materiels?: number;

  statut?: string;

  statut_normalise?: string;
};

interface MaterialDisponible
  extends Materiel {
  statut?: string;
}

type MaterielKit = Materiel & {
  kit_parent?: number | null;
  qr_code?: string;
};

type ReservationStatus =
  | "reservee"
  | "sortie"
  | "retournee"
  | "annulee";

type ProjetStatut =
  | "a_preparer"
  | "en_cours"
  | "termine"
  | "annule";

/* =========================================================
   NORMALISATION STATUT RESERVATION
========================================================= */

function normalizeReservationStatus(
  value?: string,
): ReservationStatus {
  const status = String(
    value ?? "",
  )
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

  switch (status) {
    case "sortie":
    case "en_cours":
    case "encours":
      return "sortie";

    case "retour":
    case "retourne":
    case "retournee":
    case "returned":
      return "retournee";

    case "annule":
    case "annulee":
    case "cancelled":
    case "canceled":
      return "annulee";

    case "reserve":
    case "reservee":
    default:
      return "reservee";
  }
}

/* =========================================================
   LABEL STATUT RESERVATION
========================================================= */

function reservationStatusLabel(
  value?: string,
): string {
  switch (
    normalizeReservationStatus(
      value,
    )
  ) {
    case "sortie":
      return "Sortie";

    case "retournee":
      return "Retournée";

    case "annulee":
      return "Annulée";

    case "reservee":
    default:
      return "Réservée";
  }
}

/* =========================================================
   NORMALISATION STATUT PROJET
========================================================= */

function normalizeProjectStatus(
  project: ProjetDetail,
): ProjetStatut {
  const status = String(
    project.statut_normalise ??
      project.statut ??
      "",
  )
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

  /* -------------------------------------------------------
     TERMINÉ
  ------------------------------------------------------- */

  if (
    status === "termine" ||
    status === "terminee" ||
    status === "termines" ||
    status === "terminees" ||
    status === "finished" ||
    status === "completed"
  ) {
    return "termine";
  }

  /* -------------------------------------------------------
     EN COURS
  ------------------------------------------------------- */

  if (
    status === "en_cours" ||
    status === "encours" ||
    status ===
      "en_cours_de_tournage" ||
    status === "tournage" ||
    status === "en_tournage"
  ) {
    return "en_cours";
  }

  /* -------------------------------------------------------
     ANNULÉ
  ------------------------------------------------------- */

  if (
    status === "annule" ||
    status === "annulee" ||
    status === "cancelled" ||
    status === "canceled"
  ) {
    return "annule";
  }

  /* -------------------------------------------------------
     PRÉPARATION
  ------------------------------------------------------- */

  if (
    status === "preparation" ||
    status === "en_preparation" ||
    status === "a_preparer" ||
    status === "apreparer"
  ) {
    return "a_preparer";
  }

  return "a_preparer";
}

/* =========================================================
   LABEL STATUT PROJET
========================================================= */

function projectStatusLabel(
  status: ProjetStatut,
): string {
  switch (status) {
    case "en_cours":
      return "En cours";

    case "termine":
      return "Terminé";

    case "annule":
      return "Annulé";

    case "a_preparer":
    default:
      return "En préparation";
  }
}

/* =========================================================
   FORMAT DATE
========================================================= */

function formatDate(
  value?: string | null,
): string {
  if (!value) {
    return "—";
  }

  const datePart =
    value.slice(0, 10);

  const parts =
    datePart.split("-");

  if (
    parts.length === 3
  ) {
    const [
      year,
      month,
      day,
    ] = parts;

    if (
      year.length === 4 &&
      month.length === 2 &&
      day.length === 2
    ) {
      return `${day}/${month}/${year}`;
    }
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

  return `${String(
    date.getDate(),
  ).padStart(
    2,
    "0",
  )}/${String(
    date.getMonth() + 1,
  ).padStart(
    2,
    "0",
  )}/${date.getFullYear()}`;
}

/* =========================================================
   FORMAT DATE + HEURE
========================================================= */

function formatDateTime(
  value?: string | null,
): string {
  if (!value) {
    return "—";
  }

  const date =
    new Date(value);

  if (
    Number.isNaN(
      date.getTime(),
    )
  ) {
    return formatDate(value);
  }

  return `${String(
    date.getDate(),
  ).padStart(
    2,
    "0",
  )}/${String(
    date.getMonth() + 1,
  ).padStart(
    2,
    "0",
  )}/${date.getFullYear()} à ${String(
    date.getHours(),
  ).padStart(
    2,
    "0",
  )}:${String(
    date.getMinutes(),
  ).padStart(
    2,
    "0",
  )}`;
}

/* =========================================================
   GET MATERIAL ID
========================================================= */

function getMaterialId(
  reservation: ReservationProjet,
): number {
  if (
    typeof reservation.materiel ===
    "number"
  ) {
    return reservation.materiel;
  }

  if (
    reservation.materiel &&
    typeof reservation.materiel ===
      "object"
  ) {
    return Number(
      reservation.materiel.id,
    );
  }

  return 0;
}

/* =========================================================
   GET MATERIAL NAME
========================================================= */

function getMaterialName(
  reservation: ReservationProjet,
): string {
  if (
    reservation.materiel_nom
  ) {
    return reservation.materiel_nom;
  }

  if (
    reservation.materiel &&
    typeof reservation.materiel ===
      "object"
  ) {
    return reservation.materiel.nom;
  }

  return "Matériel";
}

/* =========================================================
   GET MATERIAL QR
========================================================= */

function getMaterialQr(
  reservation: ReservationProjet,
): string {
  if (
    reservation.materiel_qr
  ) {
    return String(
      reservation.materiel_qr,
    ).trim();
  }

  if (
    reservation.materiel &&
    typeof reservation.materiel ===
      "object"
  ) {
    const materiel =
      reservation.materiel as Materiel & {
        qr_code?: string;
      };

    if (materiel.qr_code) {
      return String(
        materiel.qr_code,
      ).trim();
    }
  }

  return "";
}

/* =========================================================
   NORMALIZE MATERIAL STATUS
========================================================= */

function normalizeMaterialStatus(
  value?: string,
): string {
  return String(
    value ?? "",
  )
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
}

/* =========================================================
   EQUIPMENT / KIT CONTROL
========================================================= */

function getKitParentId(
  material: Materiel,
): number | null {
  const value = (
    material as Materiel & {
      kit_parent?: number | null;
    }
  ).kit_parent;

  if (
    value === null ||
    value === undefined
  ) {
    return null;
  }

  const id = Number(value);

  if (
    Number.isFinite(id) &&
    id > 0
  ) {
    return id;
  }

  return null;
}

function isEquipmentPrincipal(
  material: Materiel,
): boolean {
  return (
    getKitParentId(material) ===
    null
  );
}

function normalizeQrCode(
  value: string,
): string {
  return value
    .trim()
    .toUpperCase();
}

/* =========================================================
   GET EQUIPMENT QR
========================================================= */

function getEquipmentQr(
  material: Materiel,
): string {
  const value = (
    material as MaterielKit
  ).qr_code;

  return value
    ? String(value).trim()
    : "";
}

/* =========================================================
   MATERIAL STATUS LABEL
========================================================= */

function materialStatusLabel(
  value?: string,
): string {
  switch (
    normalizeMaterialStatus(value)
  ) {
    case "dispo":
    case "disponible":
      return "Disponible";

    case "tournage":
      return "En tournage";

    case "emprunte":
      return "Emprunté";

    case "maintenance":
      return "En maintenance";

    case "hors_service":
      return "Hors service";

    default:
      return value || "—";
  }
}

/* =========================================================
   COMPONENT
========================================================= */

export default function ProjectDetail() {
  const { id } =
    useParams();

  const navigate =
    useNavigate();

  const { isAdmin } =
    useAuth();

  const [project, setProject] =
    useState<ProjetDetail | null>(
      null,
    );

  const [
    availableMaterials,
    setAvailableMaterials,
  ] = useState<
    MaterialDisponible[]
  >([]);

  /* =======================================================
     ÉQUIPEMENTS / ACCESSOIRES
  ======================================================= */

  const [
    equipmentByParent,
    setEquipmentByParent,
  ] = useState<
    Record<number, Materiel[]>
  >({});

  const [
    loadingEquipment,
    setLoadingEquipment,
  ] = useState(false);

  const [
    equipmentQrCodes,
    setEquipmentQrCodes,
  ] = useState<Record<number, string>>({});

  const [loading, setLoading] =
    useState(true);

  const [
    loadingAvailable,
    setLoadingAvailable,
  ] = useState(false);

  const [error, setError] =
    useState("");

  const [addOpen, setAddOpen] =
    useState(false);

  const [
    selectedMaterials,
    setSelectedMaterials,
  ] = useState<number[]>(
    [],
  );

  const [adding, setAdding] =
    useState(false);

  /* =======================================================
     ACTION EN COURS
  ======================================================= */

  const [
    processing,
    setProcessing,
  ] = useState<number | null>(
    null,
  );

  /* =======================================================
     ACTION À CONFIRMER
  ======================================================= */

  const [
    actionTarget,
    setActionTarget,
  ] =
    useState<{
      reservation: ReservationProjet;
      action:
        | "sortie"
        | "retour"
        | "retrait";
    } | null>(null);

  /* =======================================================
     QR CODE
  ======================================================= */

  const [
    qrCode,
    setQrCode,
  ] = useState("");

  const [
    qrError,
    setQrError,
  ] = useState("");

  const [kitLoading, setKitLoading] =
    useState(false);

  /* =======================================================
     GET PROJECT PARENT IDS
  ======================================================= */

  function getProjectParentIds(
    projectData: ProjetDetail,
  ): number[] {
    const ids = new Set<number>();

    for (const reservation of
      projectData.reservations ?? []) {
      const materialId =
        getMaterialId(reservation);

      if (materialId > 0) {
        ids.add(materialId);
      }
    }

    if (ids.size === 0) {
      for (const material of
        projectData.materiels ?? []) {
        const materialId = Number(
          material.id,
        );

        if (
          materialId > 0 &&
          isEquipmentPrincipal(material)
        ) {
          ids.add(materialId);
        }
      }
    }

    return Array.from(ids);
  }

  /* =======================================================
     LOAD PROJECT EQUIPMENT
  ======================================================= */

  async function loadProjectEquipment(
    projectData: ProjetDetail,
  ) {
    const parentIds =
      getProjectParentIds(projectData);

    if (parentIds.length === 0) {
      setEquipmentByParent({});
      return;
    }

    setLoadingEquipment(true);

    try {
      const entries = await Promise.all(
        parentIds.map(
          async (parentId) => {
            const response =
              await api.get(
                endpoints.materials,
                {
                  params: {
                    kit_parent: parentId,
                  },
                },
              );

            const equipment =
              listData<Materiel>(
                response.data,
              ).filter(
                (material) =>
                  getKitParentId(
                    material,
                  ) === parentId,
              );

            return [
              parentId,
              equipment,
            ] as const;
          },
        ),
      );

      setEquipmentByParent(
        Object.fromEntries(entries),
      );
    } catch (err) {
      setEquipmentByParent({});
      setError(
        apiError(
          err,
          "Impossible de charger les équipements des kits.",
        ),
      );
    } finally {
      setLoadingEquipment(false);
    }
  }

  /* =======================================================
     LOAD PROJECT
  ======================================================= */

  async function loadProject() {
    if (!id) {
      return;
    }

    setLoading(true);
    setError("");

    try {
      const response =
        await api.get(
          `${endpoints.projects}${id}/`,
        );

      const projectData =
        response.data as ProjetDetail;

      setProject(projectData);

      await loadProjectEquipment(
        projectData,
      );
    } catch (err) {
      setError(
        apiError(
          err,
          "Impossible de charger le projet.",
        ),
      );
    } finally {
      setLoading(false);
    }
  }

  /* =======================================================
     LOAD AVAILABLE MATERIALS
  ======================================================= */

  async function loadAvailableMaterials() {
    if (!id) {
      return;
    }

    setLoadingAvailable(
      true,
    );

    try {
      const response =
        await api.get(
          `${endpoints.projects}${id}/materiels-disponibles/`,
        );

      setAvailableMaterials(
        listData<MaterialDisponible>(
          response.data,
        ),
      );
    } catch (err) {
      setError(
        apiError(
          err,
          "Impossible de charger les matériels disponibles.",
        ),
      );
    } finally {
      setLoadingAvailable(
        false,
      );
    }
  }

  /* =======================================================
     INITIAL LOAD
  ======================================================= */

  useEffect(() => {
    void loadProject();
  }, [id]);

  /* =======================================================
     PROJECT STATUS
  ======================================================= */

  const projectStatus =
    useMemo(() => {
      if (!project) {
        return "a_preparer" as ProjetStatut;
      }

      return normalizeProjectStatus(
        project,
      );
    }, [project]);

  const projectStatusText =
    projectStatusLabel(
      projectStatus,
    );

  const isProjectFinished =
    projectStatus ===
    "termine";

  const isProjectCancelled =
    projectStatus ===
    "annule";

  /* =======================================================
     PROJECT MATERIALS
  ======================================================= */

  const projectMaterials =
    useMemo(() => {
      if (!project) {
        return [];
      }

      const reservations =
        project.reservations ??
        [];

      if (
        reservations.length > 0
      ) {
        return reservations.map(
          (reservation) => ({
            reservation,
          }),
        );
      }

      return (
        project.materiels ??
        []
      ).map(
        (materiel) => ({
          reservation: {
            id: 0,
            materiel,
            materiel_nom:
              materiel.nom,
            materiel_qr:
              (
                materiel as Materiel & {
                  qr_code?: string;
                }
              ).qr_code,
            statut:
              "reservee",
          } as ReservationProjet,
        }),
      );
    }, [project]);

  /* =======================================================
     MATERIAL IDS ACTIFS
  ======================================================= */

  const projectMaterialIds =
    useMemo(() => {
      return new Set(
        projectMaterials
          .filter(
            ({
              reservation,
            }) =>
              normalizeReservationStatus(
                reservation.statut,
              ) !== "annulee",
          )
          .map(
            ({
              reservation,
            }) =>
              getMaterialId(
                reservation,
              ),
          )
          .filter(
            (materialId) =>
              Number.isFinite(
                materialId,
              ) &&
              materialId > 0,
          ),
      );
    }, [
      projectMaterials,
    ]);

  /* =======================================================
     AVAILABLE MATERIALS FOR ADD
  ======================================================= */

  const availableMaterialsForAdd =
    useMemo(() => {
      return availableMaterials.filter(
        (material) => {
          const materialId =
            Number(
              material.id,
            );

          if (
            !Number.isFinite(
              materialId,
            ) ||
            materialId <= 0
          ) {
            return false;
          }

          const status =
            normalizeMaterialStatus(
              material.statut,
            );

          const isAvailable =
            status ===
              "disponible" ||
            status === "dispo";

          const alreadyInProject =
            projectMaterialIds.has(
              materialId,
            );

          const isPrincipalEquipment =
            isEquipmentPrincipal(material);

          return (
            isAvailable &&
            isPrincipalEquipment &&
            !alreadyInProject
          );
        },
      );
    }, [
      availableMaterials,
      projectMaterialIds,
    ]);

  /* =======================================================
     OPEN ADD MODAL
  ======================================================= */

  async function openAddModal() {
    if (
      isProjectFinished ||
      isProjectCancelled
    ) {
      return;
    }

    setSelectedMaterials(
      [],
    );

    setError("");

    setAddOpen(true);

    await loadAvailableMaterials();
  }

  /* =======================================================
     CLOSE ADD MODAL
  ======================================================= */

  function closeAddModal() {
    if (adding) {
      return;
    }

    setAddOpen(false);

    setSelectedMaterials(
      [],
    );
  }

  /* =======================================================
     TOGGLE MATERIAL
  ======================================================= */

  function toggleMaterial(
    materialId: number,
  ) {
    if (
      projectMaterialIds.has(
        materialId,
      )
    ) {
      return;
    }

    setSelectedMaterials(
      (current) => {
        if (
          current.includes(
            materialId,
          )
        ) {
          return current.filter(
            (currentId) =>
              currentId !==
              materialId,
          );
        }

        return [
          ...current,
          materialId,
        ];
      },
    );
  }

  /* =======================================================
     ADD MATERIALS
  ======================================================= */

  async function addMaterials(
    event: FormEvent<HTMLFormElement>,
  ) {
    event.preventDefault();

    if (
      isProjectFinished ||
      isProjectCancelled
    ) {
      setError(
        "Un projet terminé ou annulé ne peut plus être modifié.",
      );
      return;
    }

    if (!id) {
      return;
    }

    if (
      selectedMaterials.length ===
      0
    ) {
      setError(
        "Sélectionnez au moins un matériel.",
      );
      return;
    }

    const selectedAvailableMaterials =
      selectedMaterials
        .map((materialId) =>
          availableMaterials.find(
            (material) =>
              Number(material.id) ===
              Number(materialId),
          ),
        )
        .filter(
          (material): material is MaterialDisponible =>
            Boolean(material),
        );

    const hasAccessorySelected =
      selectedAvailableMaterials.some(
        (material) =>
          !isEquipmentPrincipal(material),
      );

    if (hasAccessorySelected) {
      setError(
        "Seul un équipement principal peut être ajouté à un projet. Les accessoires d'un kit ne peuvent pas être ajoutés séparément.",
      );
      return;
    }

    const materialIdsToSend =
      selectedMaterials.filter(
        (materialId) =>
          !projectMaterialIds.has(
            materialId,
          ),
      );

    if (
      materialIdsToSend.length ===
      0
    ) {
      setError(
        "Aucun nouveau matériel à ajouter.",
      );
      return;
    }

    setAdding(true);
    setError("");

    try {
      await api.post(
        `${endpoints.projects}${id}/ajouter-materiel/`,
        {
          materiel_ids:
            materialIdsToSend,
        },
      );

      setSelectedMaterials(
        [],
      );

      setAddOpen(false);

      await loadProject();

      await loadAvailableMaterials();
    } catch (err) {
      setError(
        apiError(
          err,
          "Impossible d'ajouter les matériels.",
        ),
      );
    } finally {
      setAdding(false);
    }
  }

  /* =======================================================
     OPEN ACTION
  ======================================================= */

  function openAction(
    reservation: ReservationProjet,
    action:
      | "sortie"
      | "retour"
      | "retrait",
  ) {
    setError("");
    setQrError("");
    setQrCode("");

    setEquipmentQrCodes({});

    setActionTarget({
      reservation,
      action,
    });
  }

  /* =======================================================
     CLOSE ACTION
  ======================================================= */

  function closeAction() {
    if (
      processing !== null
    ) {
      return;
    }

    setActionTarget(
      null,
    );

    setQrCode("");
    setQrError("");
    setEquipmentQrCodes({});
  }

  /* =======================================================
     ÉTAT DU CONTRÔLE ÉQUIPEMENTS POUR LE BOUTON
  ======================================================= */

  function validateEquipmentControlForButton(
    reservation: ReservationProjet,
  ): boolean {
    const parentId =
      getMaterialId(reservation);

    const equipment =
      equipmentByParent[parentId] ??
      [];

    return equipment.every(
      (material) => {
        const equipmentId =
          Number(material.id);

        const expectedQr =
          getEquipmentQr(material);

        const currentQr =
          equipmentQrCodes[
            equipmentId
          ]?.trim() ?? "";

        return (
          Boolean(expectedQr) &&
          Boolean(currentQr) &&
          normalizeQrCode(currentQr) ===
            normalizeQrCode(expectedQr)
        );
      },
    );
  }

  /* =======================================================
     VALIDATION CONTRÔLE ÉQUIPEMENTS
  ======================================================= */

  function validateEquipmentControl(
    reservation: ReservationProjet,
  ): boolean {
    const parentId =
      getMaterialId(reservation);

    const equipment =
      equipmentByParent[parentId] ??
      [];

    if (equipment.length === 0) {
      return true;
    }

    for (const material of equipment) {
      const equipmentId =
        Number(material.id);

      const expectedQr =
        getEquipmentQr(material);

      const scannedQr =
        equipmentQrCodes[
          equipmentId
        ]?.trim() ?? "";

      if (!expectedQr) {
        setQrError(
          `Le QR Code de l'équipement « ${material.nom} » est manquant.`,
        );
        return false;
      }

      if (!scannedQr) {
        setQrError(
          `Veuillez contrôler l'équipement « ${material.nom} » et saisir ou scanner son QR Code.`,
        );
        return false;
      }

      if (
        normalizeQrCode(scannedQr) !==
        normalizeQrCode(expectedQr)
      ) {
        setQrError(
          `Le QR Code ne correspond pas à l'équipement « ${material.nom} ».`,
        );
        return false;
      }
    }

    return true;
  }

  /* =======================================================
     CHECK OUT
  ======================================================= */

  async function checkOut(
    reservation: ReservationProjet,
  ) {
    if (
      isProjectFinished ||
      isProjectCancelled
    ) {
      setError(
        "Ce projet ne peut plus être modifié.",
      );
      return;
    }

    if (!reservation.id) {
      setError(
        "Cette réservation est invalide.",
      );
      return;
    }

    const status =
      normalizeReservationStatus(
        reservation.statut,
      );

    if (
      status !== "reservee"
    ) {
      setError(
        "Ce matériel n'est pas en attente de sortie.",
      );
      return;
    }

    const scannedQr =
      qrCode.trim();

    if (!scannedQr) {
      setQrError(
        "Veuillez saisir ou scanner le QR Code du matériel.",
      );
      return;
    }

    const expectedQr =
      getMaterialQr(reservation);

    if (
      expectedQr &&
      normalizeQrCode(scannedQr) !==
        normalizeQrCode(expectedQr)
    ) {
      setQrError(
        `Le QR Code scanné ne correspond pas au matériel parent « ${getMaterialName(reservation)} » de cette réservation.`,
      );
      return;
    }

    if (!validateEquipmentControl(reservation)) {
      return;
    }

    setProcessing(
      reservation.id,
    );

    setError("");
    setQrError("");

    try {
      await api.post(
        `/reservations/${reservation.id}/check-out/`,
        {
          qr_code:
            scannedQr,
        },
      );

      setActionTarget(
        null,
      );

      setQrCode("");
      setQrError("");

      await loadProject();

      await loadAvailableMaterials();
    } catch (err) {
      setQrError(
        apiError(
          err,
          "QR Code incorrect ou matériel non autorisé pour cette sortie.",
        ),
      );
    } finally {
      setProcessing(
        null,
      );
    }
  }

  /* =======================================================
     CHECK IN
  ======================================================= */

  async function checkIn(
    reservation: ReservationProjet,
  ) {
    if (
      isProjectFinished ||
      isProjectCancelled
    ) {
      setError(
        "Ce projet ne peut plus être modifié.",
      );
      return;
    }

    if (!reservation.id) {
      setError(
        "Cette réservation est invalide.",
      );
      return;
    }

    const status =
      normalizeReservationStatus(
        reservation.statut,
      );

    if (
      status !== "sortie"
    ) {
      setError(
        "Ce matériel n'est pas actuellement sorti.",
      );
      return;
    }

    const scannedQr =
      qrCode.trim();

    if (!scannedQr) {
      setQrError(
        "Veuillez saisir ou scanner le QR Code du matériel.",
      );
      return;
    }

    const expectedQr =
      getMaterialQr(reservation);

    if (
      expectedQr &&
      normalizeQrCode(scannedQr) !==
        normalizeQrCode(expectedQr)
    ) {
      setQrError(
        `Le QR Code scanné ne correspond pas au matériel parent « ${getMaterialName(reservation)} » de cette réservation.`,
      );
      return;
    }

    if (!validateEquipmentControl(reservation)) {
      return;
    }

    setProcessing(
      reservation.id,
    );

    setError("");
    setQrError("");

    try {
      await api.post(
        `/reservations/${reservation.id}/check-in/`,
        {
          qr_code:
            scannedQr,
          notes: "",
        },
      );

      setActionTarget(
        null,
      );

      setQrCode("");
      setQrError("");

      await loadProject();

      await loadAvailableMaterials();
    } catch (err) {
      setQrError(
        apiError(
          err,
          "QR Code incorrect ou matériel non autorisé pour ce retour.",
        ),
      );
    } finally {
      setProcessing(
        null,
      );
    }
  }

  /* =======================================================
     REMOVE / CANCEL RESERVATION
  ======================================================= */

  async function removeReservation(
    reservation: ReservationProjet,
  ) {
    if (
      isProjectFinished ||
      isProjectCancelled
    ) {
      setError(
        "Ce projet ne peut plus être modifié.",
      );
      return;
    }

    if (!reservation.id) {
      setError(
        "Cette réservation est invalide.",
      );
      return;
    }

    const status =
      normalizeReservationStatus(
        reservation.statut,
      );

    if (
      status !== "reservee"
    ) {
      setError(
        "Seul un matériel réservé peut être retiré du tournage.",
      );
      return;
    }

    setProcessing(
      reservation.id,
    );

    setError("");

    try {
      await api.post(
        `/reservations/${reservation.id}/annuler/`,
      );

      setActionTarget(
        null,
      );

      await loadProject();

      await loadAvailableMaterials();
    } catch (err) {
      setError(
        apiError(
          err,
          "Impossible de retirer le matériel du tournage.",
        ),
      );
    } finally {
      setProcessing(
        null,
      );
    }
  }

  /* =======================================================
     CONFIRM ACTION
  ======================================================= */

  async function confirmAction() {
    if (
      !actionTarget
    ) {
      return;
    }

    const {
      reservation,
      action,
    } = actionTarget;

    if (
      action ===
      "sortie"
    ) {
      await checkOut(
        reservation,
      );

      return;
    }

    if (
      action ===
      "retour"
    ) {
      await checkIn(
        reservation,
      );

      return;
    }

    await removeReservation(
      reservation,
    );
  }

  /* =======================================================
     DOWNLOAD KIT PDF
  ======================================================= */

  async function downloadKit() {
    if (!id) {
      return;
    }

    setKitLoading(true);
    setError("");

    try {
      const response =
        await api.get(
          `${endpoints.projects}${id}/kit-list/`,
          {
            responseType:
              "blob",
          },
        );

      const blob =
        response.data as Blob;

      if (
        !blob ||
        blob.size === 0
      ) {
        throw new Error(
          "Le PDF généré est vide.",
        );
      }

      const url =
        window.URL.createObjectURL(
          blob,
        );

      const link =
        document.createElement(
          "a",
        );

      link.href = url;

      link.download =
        `kit-projet-${id}.pdf`;

      document.body.appendChild(
        link,
      );

      link.click();

      document.body.removeChild(
        link,
      );

      window.URL.revokeObjectURL(
        url,
      );
    } catch (err) {
      setError(
        apiError(
          err,
          "Impossible d'exporter le kit PDF.",
        ),
      );
    } finally {
      setKitLoading(
        false,
      );
    }
  }

  /* =======================================================
     LOADING
  ======================================================= */

  if (loading) {
    return <Loading />;
  }

  /* =======================================================
     PROJECT NOT FOUND
  ======================================================= */

  if (!project) {
    return (
      <div className="projects-page">

        <div className="error-box">
          {error ||
            "Projet introuvable."}
        </div>

        <Button
          type="button"
          variant="secondary"
          onClick={() =>
            navigate(
              "/projets",
            )
          }
        >
          <ArrowLeft size={17} />

          Retour aux projets
        </Button>

      </div>
    );
  }

  /* =======================================================
     TOTAL ÉQUIPEMENTS DU PROJET
  ======================================================= */

  const projectEquipmentCount =
    Object.values(
      equipmentByParent,
    ).reduce(
      (total, equipment) =>
        total + equipment.length,
      0,
    );

  /* =======================================================
     RENDER
  ======================================================= */

  return (
    <>
      <div className="projects-page">

        {/* =================================================
            HEADER
        ================================================= */}

        <div className="projects-header">

          <div>

            <Link
              to="/projets"
              className="project-back-link"
            >
              <ArrowLeft size={17} />

              Retour
            </Link>

            <h1>
              {project.nom}
            </h1>

            <p className="project-detail-subtitle">
              {formatDate(
                project.date_debut,
              )}{" "}
              →{" "}
              {formatDate(
                project.date_fin,
              )}

              {project.lieu
                ? ` · ${project.lieu}`
                : ""}
            </p>

            <span
              className={`project-status project-status-${projectStatus}`}
            >
              {projectStatusText}
            </span>

          </div>

          {/* =================================================
              HEADER ACTIONS
          ================================================= */}

          <div className="projects-actions">

            {isAdmin &&
              !isProjectFinished &&
              !isProjectCancelled && (
                <Button
                  type="button"
                  onClick={() =>
                    void openAddModal()
                  }
                >
                  <PackagePlus
                    size={18}
                  />

                  Ajouter matériel
                </Button>
              )}

            <Button
              type="button"
              variant="secondary"
              disabled={
                kitLoading
              }
              onClick={() =>
                void downloadKit()
              }
            >
              <FileDown size={18} />

              {kitLoading
                ? "Génération..."
                : "Kit PDF"}
            </Button>

          </div>

        </div>

        {/* =================================================
            ERROR
        ================================================= */}

        {error && (
          <div className="error-box">
            {error}
          </div>
        )}

        {/* =================================================
            CANCELLED NOTICE
        ================================================= */}

        {isProjectCancelled && (
          <div className="project-finished-notice">
            Projet annulé —
            consultation
            uniquement.
          </div>
        )}

        {/* =================================================
            MATERIALS
        ================================================= */}

        <section className="project-section">

          <div className="project-section-head">

            <div>

              <h2>
                Matériel du Kit
              </h2>

              <p>
                Matériel affecté à
                ce tournage
              </p>

            </div>

            <span className="project-material-count">
              {
                projectMaterials.filter(
                  ({
                    reservation,
                  }) =>
                    normalizeReservationStatus(
                      reservation.statut,
                    ) !== "annulee",
                ).length
              }{" "}
              matériel
              {projectMaterials.filter(
                ({
                  reservation,
                }) =>
                  normalizeReservationStatus(
                    reservation.statut,
                  ) !== "annulee",
              ).length > 1
                ? "s"
                : ""}
              {projectEquipmentCount > 0 && (
                <>
                  {" · "}
                  {projectEquipmentCount} équipement
                  {projectEquipmentCount > 1 ? "s" : ""}
                </>
              )}
            </span>

          </div>

          {projectMaterials.length ===
          0 ? (
            <Empty
              text="Aucun matériel n'est encore ajouté à ce tournage."
            />
          ) : (
            <div className="project-material-table-wrapper">

              <table className="project-material-table">

                <thead>
                  <tr>

                    <th>
                      Matériel
                    </th>

                    {/* <th>
                      QR Code
                    </th> */}

                    <th>
                      Sortie prévue
                    </th>

                    <th>
                      Retour prévu
                    </th>

                    <th>
                      Sortie réelle
                    </th>

                    <th>
                      Retour réel
                    </th>

                    <th>
                      Statut
                    </th>

                    {isAdmin && (
                      <th className="project-material-actions-head">
                        Actions
                      </th>
                    )}

                  </tr>
                </thead>

                <tbody>

                  {projectMaterials.map(
                    ({
                      reservation,
                    }) => {

                      const status =
                        normalizeReservationStatus(
                          reservation.statut,
                        );

                      const isProcessing =
                        processing ===
                        reservation.id;

                      const materialName =
                        getMaterialName(
                          reservation,
                        );

                      const materialQr =
                        getMaterialQr(
                          reservation,
                        );

                      const isReserved =
                        status ===
                        "reservee";

                      const isOut =
                        status ===
                        "sortie";

                      const isReturned =
                        status ===
                        "retournee";

                      const isCancelled =
                        status ===
                        "annulee";

                      return (
                        <tr
                          key={
                            reservation.id >
                            0
                              ? reservation.id
                              : `material-${getMaterialId(
                                  reservation,
                                )}`
                          }
                          className={
                            isProjectFinished
                              ? "project-material-row-finished"
                              : ""
                          }
                        >

                          {/* =================================
                              MATERIAL
                          ================================= */}

                          <td className="project-material-name-cell">

                            <div className="project-material-name">

                              <strong>
                                {
                                  materialName
                                }
                              </strong>

                            </div>

                          </td>

                          {/* =================================
                              QR CODE
                          ================================= */}

                          {/* <td className="project-material-qr-cell">

                            {materialQr ? (
                              <code>
                                {
                                  materialQr
                                }
                              </code>
                            ) : (
                              <span className="project-material-empty">
                                —
                              </span>
                            )}

                          </td> */}

                          {/* =================================
                              SORTIE PRÉVUE
                          ================================= */}

                          <td>

                            <span className="project-material-date">
                              {formatDate(
                                reservation.date_sortie_prevue,
                              )}
                            </span>

                          </td>

                          {/* =================================
                              RETOUR PRÉVU
                          ================================= */}

                          <td>

                            <span className="project-material-date">
                              {formatDate(
                                reservation.date_retour_prevue,
                              )}
                            </span>

                          </td>

                          {/* =================================
                              SORTIE RÉELLE
                          ================================= */}

                          <td>

                            {reservation.date_sortie_reelle ? (
                              <span className="project-material-date-real">
                                {formatDateTime(
                                  reservation.date_sortie_reelle,
                                )}
                              </span>
                            ) : (
                              <span className="project-material-empty">
                                —
                              </span>
                            )}

                          </td>

                          {/* =================================
                              RETOUR RÉEL
                          ================================= */}

                          <td>

                            {reservation.date_retour_reelle ? (
                              <span className="project-material-date-real">
                                {formatDateTime(
                                  reservation.date_retour_reelle,
                                )}
                              </span>
                            ) : (
                              <span className="project-material-empty">
                                —
                              </span>
                            )}

                          </td>

                          {/* =================================
                              STATUT
                          ================================= */}

                          <td>

                            <span
                              className={`project-status project-status-${status}`}
                            >
                              {reservationStatusLabel(
                                reservation.statut,
                              )}
                            </span>

                          </td>

                          {/* =================================
                              ACTIONS
                          ================================= */}

                          {isAdmin && (
                            <td className="project-material-actions-cell">

                              {!isProjectFinished &&
                                !isProjectCancelled &&
                                reservation.id >
                                  0 &&
                                !isReturned &&
                                !isCancelled && (

                                  <div className="project-material-actions">

                                    {/* =====================
                                        SORTIR
                                    ===================== */}

                                    {isReserved && (
                                      <button
                                        type="button"
                                        className="project-control-button project-control-out"
                                        title="Sortir le matériel"
                                        disabled={
                                          isProcessing
                                        }
                                        onClick={() =>
                                          openAction(
                                            reservation,
                                            "sortie",
                                          )
                                        }
                                      >

                                        <LogOut
                                          size={
                                            15
                                          }
                                        />

                                        <span>
                                          Sortir
                                        </span>

                                      </button>
                                    )}

                                    {/* =====================
                                        RETOURNER
                                    ===================== */}

                                    {isOut && (
                                      <button
                                        type="button"
                                        className="project-control-button project-control-in"
                                        title="Retourner le matériel"
                                        disabled={
                                          isProcessing
                                        }
                                        onClick={() =>
                                          openAction(
                                            reservation,
                                            "retour",
                                          )
                                        }
                                      >

                                        <LogIn
                                          size={
                                            15
                                          }
                                        />

                                        <span>
                                          Retourner
                                        </span>

                                      </button>
                                    )}

                                    {/* =====================
                                        RETIRER
                                    ===================== */}

                                    {isReserved && (
                                      <button
                                        type="button"
                                        className="project-control-button project-control-remove"
                                        title="Retirer le matériel"
                                        disabled={
                                          isProcessing
                                        }
                                        onClick={() =>
                                          openAction(
                                            reservation,
                                            "retrait",
                                          )
                                        }
                                      >

                                        <Trash2
                                          size={
                                            15
                                          }
                                        />

                                        <span>
                                          Retirer
                                        </span>

                                      </button>
                                    )}

                                  </div>
                                )}

                              {/* =========================
                                  PROCESSING
                              ========================= */}

                              {isProcessing && (
                                <span className="project-material-processing">
                                  Traitement...
                                </span>
                              )}

                              {/* =========================
                                  FINISHED
                              ========================= */}

                              {isProjectFinished && (
                                <span className="project-material-no-action">
                                  —
                                </span>
                              )}

                              {/* =========================
                                  CANCELLED
                              ========================= */}

                              {isProjectCancelled && (
                                <span className="project-material-no-action">
                                  —
                                </span>
                              )}

                            </td>
                          )}

                        </tr>
                      );
                    },
                  )}

                </tbody>

              </table>

            </div>
          )}

        </section>

      </div>

      {/* =====================================================
          ADD MATERIAL MODAL
      ===================================================== */}

      {addOpen &&
        !isProjectFinished &&
        !isProjectCancelled && (

          <div
            className="projects-modal-overlay"
            onMouseDown={(
              event,
            ) => {

              if (
                event.target ===
                event.currentTarget
              ) {
                closeAddModal();
              }

            }}
          >

            <form
              className="projects-modal"
              onSubmit={
                addMaterials
              }
            >

              <div className="projects-modal-header">

                <div>
                  <h2>
                    Ajouter du
                    matériel
                  </h2>
                </div>

                <button
                  type="button"
                  className="icon-btn"
                  onClick={
                    closeAddModal
                  }
                  disabled={
                    adding
                  }
                >
                  ×
                </button>

              </div>

              {error && (
                <div className="error-box">
                  {error}
                </div>
              )}

              {loadingAvailable ? (

                <Loading />

              ) : availableMaterialsForAdd.length ===
                0 ? (

                <div className="empty">
                  Aucun matériel
                  disponible à
                  ajouter.
                </div>

              ) : (

                <div className="project-material-select-list">

                  {availableMaterialsForAdd.map(
                    (
                      material,
                    ) => {

                      const materialId =
                        Number(
                          material.id,
                        );

                      const selected =
                        selectedMaterials.includes(
                          materialId,
                        );

                      const qrCode =
                        (
                          material as Materiel & {
                            qr_code?: string;
                          }
                        ).qr_code;

                      return (
                        <label
                          key={
                            materialId
                          }
                          className={`project-material-select-item ${
                            selected
                              ? "selected"
                              : ""
                          }`}
                        >

                          <input
                            type="checkbox"
                            checked={
                              selected
                            }
                            onChange={() =>
                              toggleMaterial(
                                materialId,
                              )
                            }
                          />

                          <span className="project-material-select-check">

                            {selected && (
                              <Check
                                size={
                                  14
                                }
                              />
                            )}

                          </span>

                          <span className="project-material-select-content">

                            <strong>
                              {
                                material.nom
                              }
                            </strong>

                            {qrCode && (
                              <small>
                                {
                                  qrCode
                                }
                              </small>
                            )}

                          </span>

                        </label>
                      );
                    },
                  )}

                </div>
              )}

              <div className="projects-modal-footer">

                <Button
                  type="button"
                  variant="secondary"
                  disabled={
                    adding
                  }
                  onClick={
                    closeAddModal
                  }
                >
                  Annuler
                </Button>

                <Button
                  type="submit"
                  disabled={
                    adding ||
                    selectedMaterials.length ===
                      0
                  }
                >
                  {adding
                    ? "Ajout..."
                    : "Ajouter"}
                </Button>

              </div>

            </form>

          </div>
        )}

      {/* =====================================================
          CONFIRMATION SORTIE / RETOUR / RETRAIT
      ===================================================== */}

      {actionTarget &&
        !isProjectFinished &&
        !isProjectCancelled && (

          <div
            className="projects-delete-overlay"
            onMouseDown={(
              event,
            ) => {

              if (
                event.target ===
                event.currentTarget
              ) {

                if (
                  processing ===
                  null
                ) {
                  closeAction();
                }

              }

            }}
          >

            <div className="projects-delete-modal">

              {/* ============================================
                  ICON
              ============================================ */}

              <div className="projects-delete-icon">

                {actionTarget.action ===
                "sortie" ? (
                  <LogOut
                    size={24}
                  />
                ) : actionTarget.action ===
                  "retour" ? (
                  <LogIn
                    size={24}
                  />
                ) : (
                  <Trash2
                    size={24}
                  />
                )}

              </div>

              {/* ============================================
                  CONTENT
              ============================================ */}

              <div className="projects-delete-content">

                <h2>

                  {actionTarget.action ===
                  "sortie"
                    ? "Sortir le matériel ?"
                    : actionTarget.action ===
                      "retour"
                    ? "Retourner le matériel ?"
                    : "Retirer le matériel ?"}

                </h2>

                <p>

                  <strong>
                    {getMaterialName(
                      actionTarget.reservation,
                    )}
                  </strong>{" "}

                  {actionTarget.action ===
                  "sortie"
                    ? "sera marqué comme sorti et affecté au tournage."
                    : actionTarget.action ===
                      "retour"
                    ? "sera marqué comme retourné et redeviendra disponible."
                    : "sera retiré de la réservation du tournage et redeviendra disponible."}

                </p>

                {/* =========================================
                    QR VERIFICATION
                ========================================= */}

                {(actionTarget.action ===
                  "sortie" ||
                  actionTarget.action ===
                    "retour") && (

                  <div className="project-qr-verification">

                    <label
                      htmlFor="project-reservation-qr"
                    >
                      QR Code du
                      matériel
                    </label>

                    <input
                      id="project-reservation-qr"
                      type="text"
                      value={
                        qrCode
                      }
                      onChange={(
                        event,
                      ) => {

                        setQrCode(
                          event.target
                            .value,
                        );

                        if (
                          qrError
                        ) {
                          setQrError(
                            "",
                          );
                        }

                      }}
                      placeholder="Saisir ou scanner le QR Code"
                      autoComplete="off"
                      autoFocus
                      disabled={
                        processing !==
                        null
                      }
                      onKeyDown={(
                        event,
                      ) => {

                        if (
                          event.key ===
                            "Enter" &&
                          qrCode.trim()
                            .length >
                            0
                        ) {

                          event.preventDefault();

                          void confirmAction();
                        }

                      }}
                    />

                    {qrError && (
                      <div className="project-qr-error">
                        {
                          qrError
                        }
                      </div>
                    )}

                    <small>

                      {actionTarget.action ===
                      "sortie"
                        ? "Scannez le QR Code du matériel à sortir. Le serveur vérifiera qu'il correspond à cette réservation."
                        : "Scannez le QR Code du matériel retourné. Le serveur vérifiera qu'il correspond à cette réservation."}

                    </small>

                  </div>
                )}

                {/* =========================================
                    CONTRÔLE DES ÉQUIPEMENTS DU KIT
                ========================================= */}

                {(actionTarget.action ===
                  "sortie" ||
                  actionTarget.action ===
                    "retour") && (

                  <div className="project-equipment-control">

                    <div className="project-equipment-control-head">
                      <div>
                        <strong>
                          Contrôle des équipements
                        </strong>

                        <small>
                          Chaque équipement inclus dans le kit doit être contrôlé avant la validation.
                        </small>
                      </div>

                      <span>
                        {(equipmentByParent[
                          getMaterialId(
                            actionTarget.reservation,
                          )
                        ] ?? []).length} équipement
                        {(equipmentByParent[
                          getMaterialId(
                            actionTarget.reservation,
                          )
                        ] ?? []).length > 1
                          ? "s"
                          : ""}
                      </span>
                    </div>

                    {loadingEquipment ? (
                      <div className="project-equipment-control-loading">
                        Chargement des équipements...
                      </div>
                    ) : (
                      (equipmentByParent[
                        getMaterialId(
                          actionTarget.reservation,
                        )
                      ] ?? []).length === 0 ? (
                        <div className="project-equipment-control-empty">
                          Aucun équipement associé à ce matériel parent.
                        </div>
                      ) : (
                        <div className="project-equipment-control-list">

                          {(equipmentByParent[
                            getMaterialId(
                              actionTarget.reservation,
                            )
                          ] ?? []).map(
                            (equipment) => {

                              const equipmentId =
                                Number(
                                  equipment.id,
                                );

                              const expectedQr =
                                getEquipmentQr(
                                  equipment,
                                );

                              const currentQr =
                                equipmentQrCodes[
                                  equipmentId
                                ] ?? "";

                              const isValid =
                                Boolean(
                                  expectedQr &&
                                  currentQr &&
                                  normalizeQrCode(
                                    currentQr,
                                  ) ===
                                    normalizeQrCode(
                                      expectedQr,
                                    ),
                                );

                              return (
                                <div
                                  key={`control-equipment-${equipmentId}`}
                                  className={`project-equipment-control-item ${
                                    isValid
                                      ? "project-equipment-control-item-valid"
                                      : ""
                                  }`}
                                >

                                  <div className="project-equipment-control-info">

                                    <strong>
                                      {
                                        equipment.nom
                                      }
                                    </strong>

                                  </div>

                                  <input
                                    type="text"
                                    value={
                                      currentQr
                                    }
                                    onChange={(
                                      event,
                                    ) => {

                                      setEquipmentQrCodes(
                                        (
                                          current,
                                        ) => ({
                                          ...current,
                                          [equipmentId]:
                                            event
                                              .target
                                              .value,
                                        }),
                                      );

                                      if (
                                        qrError
                                      ) {
                                        setQrError(
                                          "",
                                        );
                                      }

                                    }}
                                    placeholder="Scanner le QR"
                                    autoComplete="off"
                                    disabled={
                                      processing !==
                                      null
                                    }
                                  />

                                  <span className="project-equipment-control-status">

                                    {isValid
                                      ? "Contrôlé"
                                      : "À contrôler"}

                                  </span>

                                </div>
                              );
                            },
                          )}

                        </div>
                      )
                    )}

                  </div>
                )}

              </div>

              {/* ============================================
                  ACTIONS
              ============================================ */}

              <div className="projects-delete-actions">

                <button
                  type="button"
                  className="projects-delete-cancel"
                  disabled={
                    processing !==
                    null
                  }
                  onClick={
                    closeAction
                  }
                >
                  Annuler
                </button>

                <button
                  type="button"
                  className="projects-delete-confirm"
                  disabled={
                    processing !==
                      null ||
                    (
                      (
                        actionTarget.action ===
                          "sortie" ||
                        actionTarget.action ===
                          "retour"
                      ) &&
                      (
                        qrCode.trim()
                          .length ===
                          0 ||
                        !validateEquipmentControlForButton(
                          actionTarget.reservation,
                        )
                      )
                    )
                  }
                  onClick={() =>
                    void confirmAction()
                  }
                >

                  {processing !==
                  null
                    ? "Traitement..."
                    : actionTarget.action ===
                      "sortie"
                    ? "Contrôler et sortir"
                    : actionTarget.action ===
                      "retour"
                    ? "Contrôler et retourner"
                    : "Retirer"}

                </button>

              </div>

            </div>

          </div>
        )}

    </>
  );
}