import {
  type FormEvent,
  useEffect,
  useMemo,
  useState,
} from "react";

import {
  ChevronLeft,
  ChevronRight,
  LogOut,
  Pencil,
  Plus,
  RotateCcw,
  Trash2,
  X,
} from "lucide-react";

import {
  api,
  apiError,
  endpoints,
} from "../api/api";

import type { Materiel } from "../types";

import "../css/loans.css";

/* =========================================================
   TYPES
========================================================= */

type TabKey =
  | "planifie"
  | "cours"
  | "retard"
  | "historique";

type Loan = {
  id: number;

  materiel?: number | Materiel | null;
  materiel_id?: number | null;
  materiel_nom?: string | null;

  utilisateur?: number | null;
  utilisateur_nom?: string | null;

  nom_emprunteur?: string | null;

  motif?: string | null;

  date_depart_prevue?: string | null;
  date_retour_prevue?: string | null;

  date_depart_reelle?: string | null;
  date_retour_reelle?: string | null;

  montant?: number | string | null;

  statut?: string | null;

  notes?: string | null;

  created_by?: number | null;
  created_by_nom?: string | null;

  created?: string | null;
};

type LoanForm = {
  materiel: string;
  nom_emprunteur: string;
  motif: string;
  date_depart_prevue: string;
  date_retour_prevue: string;
  montant: string;
  notes: string;
};

type ToastType =
  | "success"
  | "error"
  | "info";

type Toast = {
  type: ToastType;
  message: string;
};

type FormErrors = {
  materiel?: string;
  nom_emprunteur?: string;
  date_depart_prevue?: string;
  date_retour_prevue?: string;
};

type QrErrors = {
  checkoutQr?: string;
  returnQr?: string;
};

/* =========================================================
   API RESPONSE
========================================================= */

type PaginatedResponse<T> = {
  count?: number;
  next?: string | null;
  previous?: string | null;
  results?: T[];
};

/* =========================================================
   HELPERS
========================================================= */

function getStatus(
  loan: Loan,
): TabKey | "retourne" | "annule" {
  const status = String(
    loan.statut ?? "",
  )
    .trim()
    .toLowerCase();

  if (status === "planifie") {
    return "planifie";
  }

  if (
    status === "en_cours" ||
    status === "en-cours" ||
    status === "cours"
  ) {
    return "cours";
  }

  if (
    status === "en_retard" ||
    status === "en-retard" ||
    status === "retard"
  ) {
    return "retard";
  }

  if (
    status === "retourne" ||
    status === "retourné"
  ) {
    return "retourne";
  }

  if (
    status === "annule" ||
    status === "annulé"
  ) {
    return "annule";
  }

  return "planifie";
}

function getStatusLabel(
  loan: Loan,
): string {
  const status =
    getStatus(loan);

  switch (status) {
    case "planifie":
      return "Planifié";

    case "cours":
      return "En cours";

    case "retard":
      return "En retard";

    case "retourne":
      return "Retourné";

    case "annule":
      return "Annulé";

    default:
      return "Planifié";
  }
}

function getMaterialId(
  loan: Loan,
): number | null {
  if (
    typeof loan.materiel ===
    "number"
  ) {
    return loan.materiel;
  }

  if (
    loan.materiel &&
    typeof loan.materiel ===
      "object" &&
    "id" in loan.materiel
  ) {
    return Number(
      loan.materiel.id,
    );
  }

  if (
    loan.materiel_id !==
      null &&
    loan.materiel_id !==
      undefined
  ) {
    return Number(
      loan.materiel_id,
    );
  }

  return null;
}

function getMaterialName(
  loan: Loan,
  materials: Materiel[],
): string {
  if (
    loan.materiel_nom &&
    loan.materiel_nom.trim()
  ) {
    return loan.materiel_nom.trim();
  }

  if (
    loan.materiel &&
    typeof loan.materiel ===
      "object" &&
    "nom" in loan.materiel
  ) {
    return String(
      loan.materiel.nom,
    );
  }

  const materialId =
    getMaterialId(loan);

  if (materialId !== null) {
    const material =
      materials.find(
        (item) =>
          Number(item.id) ===
          materialId,
      );

    if (material) {
      return material.nom;
    }
  }

  return "Matériel inconnu";
}

function formatDate(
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
    return value;
  }

  return new Intl.DateTimeFormat(
    "fr-FR",
    {
      dateStyle: "short",
      timeStyle: "short",
    },
  ).format(date);
}

function formatDateForInput(
  value?: string | null,
): string {
  if (!value) {
    return "";
  }

  const date =
    new Date(value);

  if (
    Number.isNaN(
      date.getTime(),
    )
  ) {
    return "";
  }

  const year =
    date.getFullYear();

  const month = String(
    date.getMonth() + 1,
  ).padStart(2, "0");

  const day = String(
    date.getDate(),
  ).padStart(2, "0");

  const hours = String(
    date.getHours(),
  ).padStart(2, "0");

  const minutes = String(
    date.getMinutes(),
  ).padStart(2, "0");

  return `${year}-${month}-${day}T${hours}:${minutes}`;
}

function formatAmount(
  value?:
    | number
    | string
    | null,
): string {
  if (
    value === null ||
    value === undefined ||
    value === ""
  ) {
    return "—";
  }

  const amount =
    Number(value);

  if (
    Number.isNaN(amount)
  ) {
    return String(value);
  }

  return new Intl.NumberFormat(
    "fr-FR",
    {
      minimumFractionDigits: 0,
      maximumFractionDigits: 2,
    },
  ).format(amount);
}

/* =========================================================
   COMPONENT
========================================================= */

export default function Loans() {
  /* =======================================================
     DATA
  ======================================================= */

  const [loans, setLoans] =
    useState<Loan[]>([]);

  const [materials, setMaterials] =
    useState<Materiel[]>([]);

  const [loading, setLoading] =
    useState(true);

  const [saving, setSaving] =
    useState(false);

  /*
   * Nombre total connu par l'API.
   */
  const [
    serverLoanCount,
    setServerLoanCount,
  ] = useState<number | null>(
    null,
  );

  /* =======================================================
     UI
  ======================================================= */

  const [activeTab, setActiveTab] =
    useState<TabKey>(
      "planifie",
    );

  const [search, setSearch] =
    useState("");

  const [page, setPage] =
    useState(1);

  const [toast, setToast] =
    useState<Toast | null>(
      null,
    );

  /* =======================================================
     MODALS
  ======================================================= */

  const [showForm, setShowForm] =
    useState(false);

  const [editingLoan, setEditingLoan] =
    useState<Loan | null>(null);

  const [deleteLoan, setDeleteLoan] =
    useState<Loan | null>(null);

  const [checkoutLoan, setCheckoutLoan] =
    useState<Loan | null>(null);

  const [returnLoan, setReturnLoan] =
    useState<Loan | null>(null);

  /* =======================================================
     FORM
  ======================================================= */

  const emptyForm: LoanForm = {
    materiel: "",
    nom_emprunteur: "",
    motif: "",
    date_depart_prevue: "",
    date_retour_prevue: "",
    montant: "",
    notes: "",
  };

  const [form, setForm] =
    useState<LoanForm>(
      emptyForm,
    );

  const [formErrors, setFormErrors] =
    useState<FormErrors>({});

  const [checkoutQr, setCheckoutQr] =
    useState("");

  const [returnQr, setReturnQr] =
    useState("");

  const [returnEtat, setReturnEtat] =
    useState("");

  const [qrErrors, setQrErrors] =
    useState<QrErrors>({});

  /* =======================================================
     PAGINATION
  ======================================================= */

  const pageSize = 8;

  /* =======================================================
     TOAST
  ======================================================= */

  function showToast(
    message: string,
    type: ToastType = "info",
  ) {
    setToast({
      message,
      type,
    });

    window.setTimeout(() => {
      setToast(null);
    }, 3500);
  }

  /* =======================================================
     LOAD LOANS
  ======================================================= */

  async function loadLoans() {
    try {
      setLoading(true);

      const response =
        await api.get(
          endpoints.loans,
        );

      const responseData =
        response.data as
          | Loan[]
          | PaginatedResponse<Loan>
          | undefined;

      if (
        Array.isArray(
          responseData,
        )
      ) {
        setLoans(
          responseData,
        );

        setServerLoanCount(
          responseData.length,
        );

        return;
      }

      if (
        responseData &&
        Array.isArray(
          responseData.results,
        )
      ) {
        setLoans(
          responseData.results,
        );

        setServerLoanCount(
          typeof responseData.count ===
            "number"
            ? responseData.count
            : responseData.results
                .length,
        );

        return;
      }

      setLoans([]);
      setServerLoanCount(0);
    } catch (error) {
      console.error(error);

      setLoans([]);
      setServerLoanCount(0);

      showToast(
        apiError(
          error,
          "Impossible de charger les emprunts.",
        ),
        "error",
      );
    } finally {
      setLoading(false);
    }
  }

  /* =======================================================
     LOAD MATERIALS
  ======================================================= */

  async function loadMaterials() {
    try {
      const response =
        await api.get(
          endpoints.materials,
        );

      const data =
        Array.isArray(
          response.data,
        )
          ? response.data
          : Array.isArray(
                response.data?.results,
              )
            ? response.data.results
            : [];

      setMaterials(data);
    } catch (error) {
      console.error(error);

      showToast(
        apiError(
          error,
          "Impossible de charger les matériels.",
        ),
        "error",
      );
    }
  }

  /* =======================================================
     INITIAL LOAD
  ======================================================= */

  useEffect(() => {
    void Promise.all([
      loadLoans(),
      loadMaterials(),
    ]);
  }, []);

  /* =======================================================
     RESET PAGE
  ======================================================= */

  useEffect(() => {
    setPage(1);
  }, [
    activeTab,
    search,
  ]);

  /* =======================================================
     FILTER
  ======================================================= */

  const filteredLoans =
    useMemo(() => {
      const query =
        search
          .trim()
          .toLowerCase();

      return loans.filter(
        (loan) => {
          const status =
            getStatus(loan);

          let matchesTab =
            false;

          switch (activeTab) {
            case "planifie":
              matchesTab =
                status ===
                "planifie";
              break;

            case "cours":
              matchesTab =
                status ===
                "cours";
              break;

            case "retard":
              matchesTab =
                status ===
                "retard";
              break;

            case "historique":
              matchesTab =
                status ===
                  "retourne" ||
                status ===
                  "annule";
              break;
          }

          if (!matchesTab) {
            return false;
          }

          if (!query) {
            return true;
          }

          const materialName =
            getMaterialName(
              loan,
              materials,
            );

          const values = [
            materialName,
            loan.nom_emprunteur ??
              "",
            loan.utilisateur_nom ??
              "",
            loan.motif ?? "",
            loan.notes ?? "",
            getStatusLabel(
              loan,
            ),
            String(loan.id),
          ];

          return values.some(
            (value) =>
              String(value)
                .toLowerCase()
                .includes(query),
          );
        },
      );
    }, [
      loans,
      materials,
      activeTab,
      search,
    ]);

  /* =======================================================
     PAGINATION
  ======================================================= */

  const totalPages =
    Math.max(
      1,
      Math.ceil(
        filteredLoans.length /
          pageSize,
      ),
    );

  useEffect(() => {
    if (
      page > totalPages
    ) {
      setPage(totalPages);
    }
  }, [
    page,
    totalPages,
  ]);

  const currentPage =
    Math.min(
      Math.max(page, 1),
      totalPages,
    );

  const paginatedLoans =
    useMemo(() => {
      const start =
        (currentPage - 1) *
        pageSize;

      return filteredLoans.slice(
        start,
        start + pageSize,
      );
    }, [
      filteredLoans,
      currentPage,
    ]);

  const displayedStart =
    filteredLoans.length ===
    0
      ? 0
      : (currentPage - 1) *
          pageSize +
        1;

  const displayedEnd =
    Math.min(
      currentPage *
        pageSize,
      filteredLoans.length,
    );

  /* =======================================================
     AVAILABLE MATERIALS
  ======================================================= */

  const availableMaterials =
    useMemo(() => {
      const currentMaterialId =
        editingLoan
          ? getMaterialId(
              editingLoan,
            )
          : null;

      return materials.filter(
        (material) => {
          const status =
            String(
              material.statut ??
                "",
            ).toLowerCase();

          const available =
            status === "dispo" ||
            status ===
              "disponible";

          if (
            currentMaterialId !==
              null &&
            Number(material.id) ===
              Number(
                currentMaterialId,
              )
          ) {
            return true;
          }

          return available;
        },
      );
    }, [
      materials,
      editingLoan,
    ]);

  /* =======================================================
     FORM OPEN
  ======================================================= */

  function openCreate() {
    setEditingLoan(null);

    setForm({
      ...emptyForm,
    });

    setFormErrors({});

    setShowForm(true);
  }

  function openEdit(
    loan: Loan,
  ) {
    setEditingLoan(loan);

    const materialId =
      getMaterialId(loan);

    setForm({
      materiel:
        materialId !== null
          ? String(materialId)
          : "",

      nom_emprunteur:
        loan.nom_emprunteur ??
        "",

      motif:
        loan.motif ?? "",

      date_depart_prevue:
        formatDateForInput(
          loan.date_depart_prevue,
        ),

      date_retour_prevue:
        formatDateForInput(
          loan.date_retour_prevue,
        ),

      montant:
        loan.montant !==
            null &&
        loan.montant !==
            undefined
          ? String(
              loan.montant,
            )
          : "",

      notes:
        loan.notes ?? "",
    });

    setFormErrors({});

    setShowForm(true);
  }

  function closeForm() {
    if (saving) {
      return;
    }

    setShowForm(false);
    setEditingLoan(null);

    setForm({
      ...emptyForm,
    });

    setFormErrors({});
  }

  /* =======================================================
     FORM VALIDATION
  ======================================================= */

  function validateForm(): boolean {
    const errors: FormErrors =
      {};

    if (
      !form.materiel.trim()
    ) {
      errors.materiel =
        "Le matériel est obligatoire.";
    }

    if (
      !form.nom_emprunteur.trim()
    ) {
      errors.nom_emprunteur =
        "Le nom de l'emprunteur est obligatoire.";
    }

    if (
      !form.date_depart_prevue
    ) {
      errors.date_depart_prevue =
        "La date de départ est obligatoire.";
    }

    if (
      !form.date_retour_prevue
    ) {
      errors.date_retour_prevue =
        "La date de retour est obligatoire.";
    }

    if (
      form.date_depart_prevue &&
      form.date_retour_prevue
    ) {
      const start =
        new Date(
          form.date_depart_prevue,
        );

      const end =
        new Date(
          form.date_retour_prevue,
        );

      if (
        Number.isNaN(
          start.getTime(),
        )
      ) {
        errors.date_depart_prevue =
          "La date de départ est invalide.";
      }

      if (
        Number.isNaN(
          end.getTime(),
        )
      ) {
        errors.date_retour_prevue =
          "La date de retour est invalide.";
      }

      if (
        !Number.isNaN(
          start.getTime(),
        ) &&
        !Number.isNaN(
          end.getTime(),
        ) &&
        end < start
      ) {
        errors.date_retour_prevue =
          "La date de retour ne peut pas être avant la date de départ.";
      }
    }

    setFormErrors(errors);

    return (
      Object.keys(errors).length ===
      0
    );
  }

  /* =======================================================
     SAVE
  ======================================================= */

  async function handleSubmit(
    event: FormEvent,
  ) {
    event.preventDefault();

    if (!validateForm()) {
      return;
    }

    try {
      setSaving(true);

      const payload = {
        materiel:
          Number(
            form.materiel,
          ),

        nom_emprunteur:
          form.nom_emprunteur.trim(),

        motif:
          form.motif.trim(),

        date_depart_prevue:
          new Date(
            form.date_depart_prevue,
          ).toISOString(),

        date_retour_prevue:
          new Date(
            form.date_retour_prevue,
          ).toISOString(),

        montant:
          form.montant.trim() !==
          ""
            ? Number(
                form.montant,
              )
            : null,

        notes:
          form.notes.trim(),
      };

      if (editingLoan) {
        await api.patch(
          `${endpoints.loans}${editingLoan.id}/`,
          payload,
        );

        showToast(
          "Emprunt modifié avec succès.",
          "success",
        );
      } else {
        await api.post(
          endpoints.loans,
          payload,
        );

        showToast(
          "Emprunt créé avec succès.",
          "success",
        );
      }

      setShowForm(false);
      setEditingLoan(null);

      setForm({
        ...emptyForm,
      });

      setFormErrors({});
      setPage(1);

      await loadLoans();
    } catch (error) {
      console.error(error);

      showToast(
        apiError(
          error,
          "Impossible d'enregistrer l'emprunt.",
        ),
        "error",
      );
    } finally {
      setSaving(false);
    }
  }

  /* =======================================================
     DELETE
  ======================================================= */

  async function handleDelete() {
    if (!deleteLoan) {
      return;
    }

    try {
      setSaving(true);

      await api.delete(
        `${endpoints.loans}${deleteLoan.id}/`,
      );

      showToast(
        "Emprunt supprimé avec succès.",
        "success",
      );

      setDeleteLoan(null);

      await loadLoans();
    } catch (error) {
      console.error(error);

      showToast(
        apiError(
          error,
          "Impossible de supprimer cet emprunt.",
        ),
        "error",
      );
    } finally {
      setSaving(false);
    }
  }

  /* =======================================================
     CHECKOUT
  ======================================================= */

  function openCheckout(
    loan: Loan,
  ) {
    setCheckoutLoan(loan);
    setCheckoutQr("");
    setQrErrors({});
  }

  function closeCheckout() {
    if (saving) {
      return;
    }

    setCheckoutLoan(null);
    setCheckoutQr("");
    setQrErrors({});
  }

  async function handleCheckout(
    event: FormEvent,
  ) {
    event.preventDefault();

    if (!checkoutLoan) {
      return;
    }

    const qr =
      checkoutQr.trim();

    if (!qr) {
      setQrErrors({
        checkoutQr:
          "Le QR Code est obligatoire.",
      });
      return;
    }

    setQrErrors({});

    try {
      setSaving(true);

      await api.post(
        `${endpoints.loans}${checkoutLoan.id}/start/`,
        {
          qr_code: qr,
        },
      );

      showToast(
        "Matériel sorti avec succès.",
        "success",
      );

      setCheckoutLoan(null);
      setCheckoutQr("");
      setQrErrors({});

      await Promise.all([
        loadLoans(),
        loadMaterials(),
      ]);
    } catch (error) {
      console.error(error);

      showToast(
        apiError(
          error,
          "Impossible d'effectuer la sortie.",
        ),
        "error",
      );
    } finally {
      setSaving(false);
    }
  }

  /* =======================================================
     RETURN
  ======================================================= */

  function openReturn(
    loan: Loan,
  ) {
    setReturnLoan(loan);
    setReturnQr("");
    setReturnEtat("");
    setQrErrors({});
  }

  function closeReturn() {
    if (saving) {
      return;
    }

    setReturnLoan(null);
    setReturnQr("");
    setReturnEtat("");
    setQrErrors({});
  }

  async function handleReturn(
    event: FormEvent,
  ) {
    event.preventDefault();

    if (!returnLoan) {
      return;
    }

    const qr =
      returnQr.trim();

    if (!qr) {
      setQrErrors({
        returnQr:
          "Le QR Code est obligatoire.",
      });
      return;
    }

    if (!returnEtat) {
      showToast(
        "Veuillez sélectionner l'état du matériel.",
        "error",
      );
      return;
    }

    setQrErrors({});

    try {
      setSaving(true);

      await api.post(
        `${endpoints.loans}${returnLoan.id}/retourner/`,
        {
          qr_code: qr,
          etat: returnEtat,
        },
      );

      showToast(
        "Matériel retourné et état enregistré avec succès.",
        "success",
      );

      setReturnLoan(null);
      setReturnQr("");
      setReturnEtat("");
      setQrErrors({});

      await Promise.all([
        loadLoans(),
        loadMaterials(),
      ]);
    } catch (error) {
      console.error(error);

      showToast(
        apiError(
          error,
          "Impossible d'effectuer le retour.",
        ),
        "error",
      );
    } finally {
      setSaving(false);
    }
  }

  /* =======================================================
     RENDER
  ======================================================= */

  return (
    <div className="loans-page">

      {/* =================================================
          HEADER
      ================================================= */}

      <div className="loans-header">

        <div>
          <h1>
            Emprunts
          </h1>

          <p>
            Gestion des emprunts et des retours de matériel
          </p>
        </div>

        <button
          type="button"
          className="loans-add-button"
          onClick={openCreate}
        >
          <Plus size={18} />

          <span>
            Nouvel emprunt
          </span>
        </button>

      </div>

      {/* =================================================
          TOOLBAR
      ================================================= */}

      <div className="loans-toolbar">

        <div className="loans-tabs">

          <button
            type="button"
            className={
              activeTab ===
              "planifie"
                ? "active"
                : ""
            }
            onClick={() =>
              setActiveTab(
                "planifie",
              )
            }
          >
            Planifié
          </button>

          <button
            type="button"
            className={
              activeTab ===
              "cours"
                ? "active"
                : ""
            }
            onClick={() =>
              setActiveTab(
                "cours",
              )
            }
          >
            En cours
          </button>

          <button
            type="button"
            className={
              activeTab ===
              "retard"
                ? "active"
                : ""
            }
            onClick={() =>
              setActiveTab(
                "retard",
              )
            }
          >
            En retard
          </button>

          <button
            type="button"
            className={
              activeTab ===
              "historique"
                ? "active"
                : ""
            }
            onClick={() =>
              setActiveTab(
                "historique",
              )
            }
          >
            Historique
          </button>

        </div>

        <div className="loans-search">

          <input
            type="search"
            placeholder="Rechercher un emprunt..."
            value={search}
            onChange={(event) =>
              setSearch(
                event.target.value,
              )
            }
          />

        </div>

      </div>

      {/* =================================================
          CONTENT
      ================================================= */}

      <div className="loans-card">

        {loading ? (

          <div className="loans-loading">
            Chargement des emprunts...
          </div>

        ) : paginatedLoans.length ===
          0 ? (

          <div className="loans-empty">

            <h3>
              Aucun emprunt
            </h3>

            <p>
              Aucun emprunt ne correspond aux critères sélectionnés.
            </p>

          </div>

        ) : (

          <div className="loans-table-wrapper">

            <table className="loans-table">

              <thead>
                <tr>

                  <th>
                    Matériel
                  </th>

                  <th>
                    Emprunteur
                  </th>

                  <th
                    style={{
                      paddingLeft:
                        "60px",
                    }}
                  >
                    Motif
                  </th>

                  <th>
                    Départ prévu
                  </th>

                  <th>
                    Sortie réelle
                  </th>

                  <th>
                    Retour prévu
                  </th>

                  <th>
                    Retour réel
                  </th>

                  <th>
                    Montant
                  </th>

                  {activeTab !==
                    "historique" && (
                    <th
                      style={{
                        paddingLeft:
                          "60px",
                      }}
                    >
                      Actions
                    </th>
                  )}

                </tr>
              </thead>

              <tbody>

                {paginatedLoans.map(
                  (loan) => {
                    const status =
                      getStatus(
                        loan,
                      );

                    const materialName =
                      getMaterialName(
                        loan,
                        materials,
                      );

                    const isHistory =
                      status ===
                        "retourne" ||
                      status ===
                        "annule";

                    return (
                      <tr
                        key={
                          loan.id
                        }
                      >

                        {/* MATERIAL */}

                        <td>
                          <div className="loan-material">

                            <div className="loan-material-name">
                              {
                                materialName
                              }
                            </div>

                          </div>
                        </td>

                        {/* EMPRUNTEUR */}

                        <td>
                          <div className="loan-user">
                            {loan.nom_emprunteur?.trim() ||
                              "Nom non renseigné"}
                          </div>
                        </td>

                        {/* MOTIF */}

                        <td>
                          <div
                            className="loan-motif"
                            title={
                              loan.motif?.trim() ||
                              undefined
                            }
                          >
                            {loan.motif?.trim() ||
                              "—"}
                          </div>
                        </td>

                        {/* DEPART PREVU */}

                        <td>
                          <div className="loan-date">
                            {formatDate(
                              loan.date_depart_prevue,
                            )}
                          </div>
                        </td>

                        {/* SORTIE REELLE */}

                        <td>
                          <div
                            className={`loan-date ${
                              loan.date_depart_reelle
                                ? "loan-date-real"
                                : "loan-date-empty"
                            }`}
                          >
                            {formatDate(
                              loan.date_depart_reelle,
                            )}
                          </div>
                        </td>

                        {/* RETOUR PREVU */}

                        <td>
                          <div className="loan-date">
                            {formatDate(
                              loan.date_retour_prevue,
                            )}
                          </div>
                        </td>

                        {/* RETOUR REEL */}

                        <td>
                          <div
                            className={`loan-date ${
                              loan.date_retour_reelle
                                ? "loan-date-real"
                                : "loan-date-empty"
                            }`}
                          >
                            {formatDate(
                              loan.date_retour_reelle,
                            )}
                          </div>
                        </td>

                        {/* MONTANT */}

                        <td>
                          <div className="loan-amount">
                            {formatAmount(
                              loan.montant,
                            )}
                          </div>
                        </td>

                        {/* ACTIONS */}

                        {!isHistory && (
                          <td>
                            <div className="loan-actions">

                              {status ===
                                "planifie" && (
                                <button
                                  type="button"
                                  className="loan-action checkout"
                                  title="Effectuer la sortie"
                                  onClick={() =>
                                    openCheckout(
                                      loan,
                                    )
                                  }
                                >
                                  <LogOut
                                    size={16}
                                  />

                                  <span>
                                    Sortie
                                  </span>
                                </button>
                              )}

                              {(status ===
                                "cours" ||
                                status ===
                                  "retard") && (
                                <button
                                  type="button"
                                  className="loan-action return"
                                  title="Effectuer le retour"
                                  onClick={() =>
                                    openReturn(
                                      loan,
                                    )
                                  }
                                >
                                  <RotateCcw
                                    size={16}
                                  />

                                  <span>
                                    Retour
                                  </span>
                                </button>
                              )}

                              <button
                                type="button"
                                className="loan-icon-button edit"
                                title="Modifier"
                                onClick={() =>
                                  openEdit(
                                    loan,
                                  )
                                }
                              >
                                <Pencil
                                  size={16}
                                />
                              </button>

                              <button
                                type="button"
                                className="loan-icon-button delete"
                                title="Supprimer"
                                onClick={() =>
                                  setDeleteLoan(
                                    loan,
                                  )
                                }
                              >
                                <Trash2
                                  size={16}
                                />
                              </button>

                            </div>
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

        {/* =================================================
            PAGINATION
        ================================================= */}

        {!loading &&
          filteredLoans.length > 0 && (
            <div className="loans-pagination">

              <div className="loans-pagination-navigation">

                <button
                  type="button"
                  className="loans-pagination-button"
                  disabled={
                    currentPage <= 1
                  }
                  onClick={() =>
                    setPage(
                      (value) =>
                        Math.max(
                          1,
                          value - 1,
                        ),
                    )
                  }
                  aria-label="Page précédente"
                  title="Page précédente"
                >
                  <ChevronLeft
                    size={17}
                  />

                  <span>
                    Précédent
                  </span>
                </button>

                <div className="loans-pagination-page">
                  Page{" "}
                  {currentPage}
                  {" / "}
                  {totalPages}
                </div>

                <button
                  type="button"
                  className="loans-pagination-button"
                  disabled={
                    currentPage >=
                    totalPages
                  }
                  onClick={() =>
                    setPage(
                      (value) =>
                        Math.min(
                          totalPages,
                          value + 1,
                        ),
                    )
                  }
                  aria-label="Page suivante"
                  title="Page suivante"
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

      </div>

      {/* =================================================
          TOAST
      ================================================= */}

      {toast && (
        <div
          className={`loans-toast ${toast.type}`}
        >
          {toast.message}
        </div>
      )}

      {/* =================================================
          CREATE / EDIT MODAL
      ================================================= */}

      {showForm && (
        <div className="modal-overlay">

          <div className="modal-card loans-form-modal">

            <div className="modal-header">

              <div>

                <h2>
                  {editingLoan
                    ? "Modifier l'emprunt"
                    : "Nouvel emprunt"}
                </h2>

                <p>
                  Renseignez les informations de l'emprunt.
                </p>

              </div>

              <button
                type="button"
                className="modal-close"
                onClick={
                  closeForm
                }
                disabled={
                  saving
                }
              >
                <X size={20} />
              </button>

            </div>

            {/* =================================================
                FORMULAIRE 2 COLONNES
            ================================================= */}

            <form
              onSubmit={
                handleSubmit
              }
              className="loans-form"
              noValidate
            >

              {/* =================================================
                  LIGNE 1
                  MATÉRIEL | NOM EMPRUNTEUR
              ================================================= */}

              {/* MATERIAL */}

              <div
                className={`form-group ${
                  formErrors.materiel
                    ? "has-error"
                    : ""
                }`}
              >

                <label htmlFor="loan-material">
                  Matériel
                </label>

                <select
                  id="loan-material"
                  value={
                    form.materiel
                  }
                  onChange={(
                    event,
                  ) => {
                    setForm(
                      (
                        current,
                      ) => ({
                        ...current,
                        materiel:
                          event.target
                            .value,
                      }),
                    );

                    if (
                      event.target
                        .value
                    ) {
                      setFormErrors(
                        (
                          current,
                        ) => ({
                          ...current,
                          materiel:
                            undefined,
                        }),
                      );
                    }
                  }}
                  disabled={
                    saving
                  }
                  aria-invalid={
                    !!formErrors.materiel
                  }
                >

                  <option value="">
                    Sélectionner un matériel
                  </option>

                  {availableMaterials.map(
                    (
                      material,
                    ) => (
                      <option
                        key={
                          material.id
                        }
                        value={
                          material.id
                        }
                      >
                        {
                          material.nom
                        }
                      </option>
                    ),
                  )}

                </select>

                {formErrors.materiel && (
                  <span className="form-error">
                    {
                      formErrors.materiel
                    }
                  </span>
                )}

              </div>

              {/* NOM EMPRUNTEUR */}

              <div
                className={`form-group ${
                  formErrors.nom_emprunteur
                    ? "has-error"
                    : ""
                }`}
              >

                <label htmlFor="loan-borrower">
                  Nom de l'emprunteur
                </label>

                <input
                  id="loan-borrower"
                  type="text"
                  value={
                    form.nom_emprunteur
                  }
                  onChange={(
                    event,
                  ) => {
                    setForm(
                      (
                        current,
                      ) => ({
                        ...current,
                        nom_emprunteur:
                          event.target
                            .value,
                      }),
                    );

                    if (
                      event.target.value.trim()
                    ) {
                      setFormErrors(
                        (
                          current,
                        ) => ({
                          ...current,
                          nom_emprunteur:
                            undefined,
                        }),
                      );
                    }
                  }}
                  placeholder="Nom et prénom de la personne qui emprunte"
                  disabled={
                    saving
                  }
                  aria-invalid={
                    !!formErrors.nom_emprunteur
                  }
                />

                {formErrors.nom_emprunteur ? (
                  <span className="form-error">
                    {
                      formErrors.nom_emprunteur
                    }
                  </span>
                ) : (
                  <small>
                    Indiquez le nom de la personne qui prend réellement le matériel.
                  </small>
                )}

              </div>

              {/* =================================================
                  LIGNE 2
                  MOTIF | MONTANT
              ================================================= */}

              {/* MOTIF */}

              <div className="form-group">

                <label htmlFor="loan-motif">
                  Motif
                </label>

                <input
                  id="loan-motif"
                  type="text"
                  value={
                    form.motif
                  }
                  onChange={(
                    event,
                  ) =>
                    setForm(
                      (
                        current,
                      ) => ({
                        ...current,
                        motif:
                          event.target
                            .value,
                      }),
                    )
                  }
                  placeholder="Motif de l'emprunt"
                  disabled={
                    saving
                  }
                />

              </div>

              {/* MONTANT */}

              <div className="form-group">

                <label htmlFor="loan-amount">
                  Montant
                </label>

                <input
                  id="loan-amount"
                  type="number"
                  min="0"
                  step="0.01"
                  value={
                    form.montant
                  }
                  onChange={(
                    event,
                  ) =>
                    setForm(
                      (
                        current,
                      ) => ({
                        ...current,
                        montant:
                          event.target
                            .value,
                      }),
                    )
                  }
                  placeholder="0"
                  disabled={
                    saving
                  }
                />

              </div>

              {/* =================================================
                  LIGNE 3
                  DÉPART PRÉVU | RETOUR PRÉVU
              ================================================= */}

              {/* DÉPART PRÉVU */}

              <div
                className={`form-group ${
                  formErrors.date_depart_prevue
                    ? "has-error"
                    : ""
                }`}
              >

                <label htmlFor="loan-start">
                  Départ prévu
                </label>

                <input
                  id="loan-start"
                  type="datetime-local"
                  value={
                    form.date_depart_prevue
                  }
                  onChange={(
                    event,
                  ) => {
                    setForm(
                      (
                        current,
                      ) => ({
                        ...current,
                        date_depart_prevue:
                          event.target
                            .value,
                      }),
                    );

                    if (
                      event.target
                        .value
                    ) {
                      setFormErrors(
                        (
                          current,
                        ) => ({
                          ...current,
                          date_depart_prevue:
                            undefined,
                        }),
                      );
                    }
                  }}
                  disabled={
                    saving
                  }
                  aria-invalid={
                    !!formErrors.date_depart_prevue
                  }
                />

                {formErrors.date_depart_prevue && (
                  <span className="form-error">
                    {
                      formErrors.date_depart_prevue
                    }
                  </span>
                )}

              </div>

              {/* RETOUR PRÉVU */}

              <div
                className={`form-group ${
                  formErrors.date_retour_prevue
                    ? "has-error"
                    : ""
                }`}
              >

                <label htmlFor="loan-end">
                  Retour prévu
                </label>

                <input
                  id="loan-end"
                  type="datetime-local"
                  value={
                    form.date_retour_prevue
                  }
                  onChange={(
                    event,
                  ) => {
                    setForm(
                      (
                        current,
                      ) => ({
                        ...current,
                        date_retour_prevue:
                          event.target
                            .value,
                      }),
                    );

                    if (
                      event.target
                        .value
                    ) {
                      setFormErrors(
                        (
                          current,
                        ) => ({
                          ...current,
                          date_retour_prevue:
                            undefined,
                        }),
                      );
                    }
                  }}
                  disabled={
                    saving
                  }
                  aria-invalid={
                    !!formErrors.date_retour_prevue
                  }
                />

                {formErrors.date_retour_prevue && (
                  <span className="form-error">
                    {
                      formErrors.date_retour_prevue
                    }
                  </span>
                )}

              </div>

              {/* =================================================
                  LIGNE 4
                  NOTES — PLEINE LARGEUR
              ================================================= */}

              <div className="form-group full-width">

                <label htmlFor="loan-notes">
                  Notes
                </label>

                <textarea
                  id="loan-notes"
                  rows={4}
                  value={
                    form.notes
                  }
                  onChange={(
                    event,
                  ) =>
                    setForm(
                      (
                        current,
                      ) => ({
                        ...current,
                        notes:
                          event.target
                            .value,
                      }),
                    )
                  }
                  placeholder="Notes supplémentaires..."
                  disabled={
                    saving
                  }
                />

              </div>

              {/* =================================================
                  FOOTER — PLEINE LARGEUR
              ================================================= */}

              <div className="modal-footer">

                <button
                  type="button"
                  className="btn-secondary"
                  onClick={
                    closeForm
                  }
                  disabled={
                    saving
                  }
                >
                  Annuler
                </button>

                <button
                  type="submit"
                  className="btn-primary"
                  disabled={
                    saving
                  }
                >
                  {saving
                    ? "Enregistrement..."
                    : editingLoan
                      ? "Enregistrer"
                      : "Créer l'emprunt"}
                </button>

              </div>

            </form>

          </div>

        </div>
      )}

      {/* =================================================
          CHECKOUT MODAL
      ================================================= */}

      {checkoutLoan && (
        <div className="modal-overlay">

          <div className="modal-card qr-modal">

            <div className="modal-header">

              <div>

                <h2>
                  Sortie du matériel
                </h2>

                <p>
                  {getMaterialName(
                    checkoutLoan,
                    materials,
                  )}
                </p>

              </div>

              <button
                type="button"
                className="modal-close"
                onClick={
                  closeCheckout
                }
                disabled={
                  saving
                }
              >
                <X size={20} />
              </button>

            </div>

            <form
              onSubmit={
                handleCheckout
              }
              className="qr-form"
              noValidate
            >

              <div
                className={`form-group ${
                  qrErrors.checkoutQr
                    ? "has-error"
                    : ""
                }`}
              >

                <label htmlFor="checkout-qr">
                  QR Code du matériel
                  <span className="required-mark">
                    *
                  </span>
                </label>

                <input
                  id="checkout-qr"
                  type="text"
                  value={
                    checkoutQr
                  }
                  onChange={(
                    event,
                  ) => {
                    setCheckoutQr(
                      event.target
                        .value,
                    );

                    if (
                      event.target.value.trim()
                    ) {
                      setQrErrors(
                        (
                          current,
                        ) => ({
                          ...current,
                          checkoutQr:
                            undefined,
                        }),
                      );
                    }
                  }}
                  placeholder="Scanner ou saisir le QR Code"
                  autoFocus
                  disabled={
                    saving
                  }
                  aria-invalid={
                    !!qrErrors.checkoutQr
                  }
                />

                {qrErrors.checkoutQr ? (
                  <span className="form-error">
                    {
                      qrErrors.checkoutQr
                    }
                  </span>
                ) : (
                  <small>
                    Scannez ou saisissez le QR Code présent sur le matériel.
                  </small>
                )}

              </div>

              <div className="modal-footer">

                <button
                  type="button"
                  className="btn-secondary"
                  onClick={
                    closeCheckout
                  }
                  disabled={
                    saving
                  }
                >
                  Annuler
                </button>

                <button
                  type="submit"
                  className="btn-primary"
                  disabled={
                    saving
                  }
                >
                  {saving
                    ? "Traitement..."
                    : "Confirmer la sortie"}
                </button>

              </div>

            </form>

          </div>

        </div>
      )}

      {/* =================================================
          RETURN MODAL
      ================================================= */}

      {returnLoan && (
        <div className="modal-overlay">

          <div className="modal-card qr-modal">

            <div className="modal-header">

              <div>

                <h2>
                  Retour du matériel
                </h2>

                <p>
                  {getMaterialName(
                    returnLoan,
                    materials,
                  )}
                </p>

              </div>

              <button
                type="button"
                className="modal-close"
                onClick={
                  closeReturn
                }
                disabled={
                  saving
                }
              >
                <X size={20} />
              </button>

            </div>

            <form
              onSubmit={
                handleReturn
              }
              className="qr-form"
              noValidate
            >

              {/* QR */}

              <div
                className={`form-group ${
                  qrErrors.returnQr
                    ? "has-error"
                    : ""
                }`}
              >

                <label htmlFor="return-qr">
                  QR Code du matériel
                  <span className="required-mark">
                    *
                  </span>
                </label>

                <input
                  id="return-qr"
                  type="text"
                  value={
                    returnQr
                  }
                  onChange={(
                    event,
                  ) => {
                    setReturnQr(
                      event.target
                        .value,
                    );

                    if (
                      event.target.value.trim()
                    ) {
                      setQrErrors(
                        (
                          current,
                        ) => ({
                          ...current,
                          returnQr:
                            undefined,
                        }),
                      );
                    }
                  }}
                  placeholder="Scanner ou saisir le QR Code"
                  autoFocus
                  disabled={
                    saving
                  }
                  aria-invalid={
                    !!qrErrors.returnQr
                  }
                />

                {qrErrors.returnQr ? (
                  <span className="form-error">
                    {
                      qrErrors.returnQr
                    }
                  </span>
                ) : (
                  <small>
                    Scannez ou saisissez le QR Code présent sur le matériel.
                  </small>
                )}

              </div>

              {/* ETAT */}

              <div className="form-group">

                <label htmlFor="return-etat">
                  État du matériel
                  <span className="required-mark">
                    *
                  </span>
                </label>

                <select
                  id="return-etat"
                  value={
                    returnEtat
                  }
                  onChange={(
                    event,
                  ) =>
                    setReturnEtat(
                      event.target
                        .value,
                    )
                  }
                  disabled={
                    saving
                  }
                  required
                >

                  <option value="">
                    Sélectionner l'état du matériel
                  </option>

                  <option value="bon">
                    Bon
                  </option>

                  <option value="use">
                    Usé
                  </option>

                  <option value="hs">
                    Hors Service
                  </option>

                </select>

                <small>
                  L'état sélectionné sera enregistré directement sur le matériel lors du retour.
                </small>

              </div>

              {/* FOOTER */}

              <div className="modal-footer">

                <button
                  type="button"
                  className="btn-secondary"
                  onClick={
                    closeReturn
                  }
                  disabled={
                    saving
                  }
                >
                  Annuler
                </button>

                <button
                  type="submit"
                  className="btn-primary"
                  disabled={
                    saving
                  }
                >
                  {saving
                    ? "Traitement..."
                    : "Confirmer le retour"}
                </button>

              </div>

            </form>

          </div>

        </div>
      )}

      {/* =================================================
          DELETE MODAL
      ================================================= */}

      {deleteLoan && (
        <div className="modal-overlay">

          <div className="modal-card delete-modal">

            <div className="modal-header">

              <div>

                <h2>
                  Supprimer l'emprunt
                </h2>

                <p>
                  Cette action est irréversible.
                </p>

              </div>

              <button
                type="button"
                className="modal-close"
                onClick={() =>
                  setDeleteLoan(
                    null,
                  )
                }
                disabled={
                  saving
                }
              >
                <X size={20} />
              </button>

            </div>

            <div className="delete-content">

              <p>
                Voulez-vous vraiment supprimer l'emprunt de{" "}

                <strong>
                  {getMaterialName(
                    deleteLoan,
                    materials,
                  )}
                </strong>
                ?
              </p>

            </div>

            <div className="modal-footer">

              <button
                type="button"
                className="btn-secondary"
                onClick={() =>
                  setDeleteLoan(
                    null,
                  )
                }
                disabled={
                  saving
                }
              >
                Annuler
              </button>

              <button
                type="button"
                className="btn-danger"
                onClick={
                  handleDelete
                }
                disabled={
                  saving
                }
              >
                {saving
                  ? "Suppression..."
                  : "Supprimer"}
              </button>

            </div>

          </div>

        </div>
      )}

    </div>
  );
}