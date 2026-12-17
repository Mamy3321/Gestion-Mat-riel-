import {
  type ChangeEvent,
  type FormEvent,
  useEffect,
  useMemo,
  useState,
} from "react";

import {
  ChevronLeft,
  ChevronRight,
  Image,
  Plus,
  Trash2,
  X,
  Package,
  Layers3,
} from "lucide-react";

import {
  api,
  apiError,
  endpoints,
} from "../api/api";

import type {
  Categorie,
  Materiel,
} from "../types";

import "../css/MaterielForm.css";

/* =========================================================
   TYPES
========================================================= */

type MaterielWithDetails = Materiel & {
  categorie_nom?: string;
  kit_parent_nom?: string | null;
  photo?: string | null;
  kit_parent?: number | null;
};

type MaterielFormProps = {
  open: boolean;
  editing: MaterielWithDetails | null;
  categories: Categorie[];
  onClose: () => void;
  onSuccess: (message: string) => void;
  onError: (message: string) => void;
};

type MaterielType =
  | "simple"
  | "kit"
  | "equipement";

type FormState = {
  nom: string;
  categorie: string;
  marque: string;
  modele: string;
  numero_serie: string;
  etat: string;
  statut: string;
};

type EquipmentForm = {
  id: number;

  nom: string;
  categorie: string;
  marque: string;
  modele: string;
  numero_serie: string;
  etat: string;

  photo: File | null;
  photoPreview: string | null;
  isExisting?: boolean;
  removeExistingPhoto?: boolean;
};

type ParentKit = MaterielWithDetails;

/* =========================================================
   CONSTANTS
========================================================= */

const EMPTY_FORM: FormState = {
  nom: "",
  categorie: "",
  marque: "",
  modele: "",
  numero_serie: "",
  etat: "bon",
  statut: "disponible",
};

const EQUIPMENT_PAGE_SIZE = 1;

const ETAT_OPTIONS = [
  {
    value: "neuf",
    label: "Neuf",
  },
  {
    value: "bon",
    label: "Bon",
  },
  {
    value: "use",
    label: "Usé",
  },
  {
    value: "hs",
    label: "HS",
  },
];

/*
 * IMPORTANT :
 * "tournage" n'est volontairement pas présent ici.
 *
 * Le statut "tournage" est géré automatiquement
 * par le système lorsqu'un matériel est utilisé
 * dans un projet / une réservation.
 *
 * Les statuts modifiables manuellement sont :
 * - disponible
 * - maintenance
 * - hors_service
 */
const STATUT_OPTIONS = [
  {
    value: "disponible",
    label: "Disponible",
  },
  {
    value: "maintenance",
    label: "En maintenance",
  },
  {
    value: "hors_service",
    label: "Hors service",
  },
];

/* =========================================================
   HELPERS
========================================================= */

function getCategoryId(
  category:
    | number
    | Categorie
    | null
    | undefined,
): string {
  if (typeof category === "number") {
    return String(category);
  }

  if (
    typeof category === "object" &&
    category !== null &&
    "id" in category
  ) {
    return String(category.id);
  }

  return "";
}

function getErrorMessage(
  error: unknown,
): string {
  const message = apiError(error);

  if (message) {
    return message;
  }

  return "Une erreur est survenue.";
}

function getPhotoUrl(
  photo: string | null | undefined,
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
    value.startsWith("https://") ||
    value.startsWith("blob:")
  ) {
    return value;
  }

  return value;
}

/*
 * Normalisation du statut.
 *
 * Permet d'éviter qu'une ancienne valeur
 * "dispo" empêche l'enregistrement.
 */
function normalizeStatut(
  statut: string | null | undefined,
): string {
  if (statut === "dispo") {
    return "disponible";
  }

  if (
    statut === "maintenance" ||
    statut === "hors_service" ||
    statut === "disponible"
  ) {
    return statut;
  }

  return "disponible";
}

function createEquipment(): EquipmentForm {
  return {
    id:
      Date.now() +
      Math.floor(Math.random() * 100000),

    nom: "",
    categorie: "",
    marque: "",
    modele: "",
    numero_serie: "",
    etat: "bon",

    photo: null,
    photoPreview: null,

    isExisting: false,
    removeExistingPhoto: false,
  };
}

/* =========================================================
   COMPONENT
========================================================= */

export default function MaterielForm({
  open,
  editing,
  categories,
  onClose,
  onSuccess,
  onError,
}: MaterielFormProps) {
  /* -------------------------------------------------------
     FORM PRINCIPAL
  ------------------------------------------------------- */

  const [form, setForm] =
    useState<FormState>(EMPTY_FORM);

  /* -------------------------------------------------------
     TYPE DE MATERIEL
  ------------------------------------------------------- */

  const [materielType, setMaterielType] =
    useState<MaterielType>("simple");

  /* -------------------------------------------------------
     KIT PARENT POUR UN EQUIPEMENT
  ------------------------------------------------------- */

  const [kitParent, setKitParent] =
    useState<string>("");

  const [kits, setKits] =
    useState<ParentKit[]>([]);

  const [loadingKits, setLoadingKits] =
    useState(false);

  /* -------------------------------------------------------
     EQUIPEMENTS D'UN KIT
  ------------------------------------------------------- */

  const [equipments, setEquipments] =
    useState<EquipmentForm[]>([]);

  const [loadingEquipments, setLoadingEquipments] =
    useState(false);

  const [deletedEquipmentIds, setDeletedEquipmentIds] =
    useState<number[]>([]);

  /* -------------------------------------------------------
     PAGINATION EQUIPEMENTS
  ------------------------------------------------------- */

  const [equipmentPage, setEquipmentPage] =
    useState(1);

  /* -------------------------------------------------------
     PHOTO PRINCIPALE
  ------------------------------------------------------- */

  const [photo, setPhoto] =
    useState<File | null>(null);

  const [photoPreview, setPhotoPreview] =
    useState<string | null>(null);

  const [removeExistingPhoto, setRemoveExistingPhoto] =
    useState(false);

  /* -------------------------------------------------------
     UI
  ------------------------------------------------------- */

  const [saving, setSaving] =
    useState(false);

  const [fieldErrors, setFieldErrors] =
    useState<Record<string, string>>({});

  const [error, setError] =
    useState("");

  /* =======================================================
     CATEGORIES MEMO
  ======================================================= */

  const sortedCategories = useMemo(
    () =>
      [...categories].sort((a, b) =>
        a.nom.localeCompare(
          b.nom,
          "fr",
        ),
      ),
    [categories],
  );

  /* =======================================================
     PAGINATION CALCUL
  ======================================================= */

  const totalEquipmentPages =
    Math.max(
      1,
      Math.ceil(
        equipments.length /
          EQUIPMENT_PAGE_SIZE,
      ),
    );

  const safeEquipmentPage =
    Math.min(
      Math.max(
        equipmentPage,
        1,
      ),
      totalEquipmentPages,
    );

  const equipmentStartIndex =
    (safeEquipmentPage - 1) *
    EQUIPMENT_PAGE_SIZE;

  const visibleEquipments =
    equipments.slice(
      equipmentStartIndex,
      equipmentStartIndex +
        EQUIPMENT_PAGE_SIZE,
    );

  /* =======================================================
     CHARGER LES KITS
  ======================================================= */

  useEffect(() => {
    if (!open) {
      return;
    }

    const loadKits = async () => {
      try {
        setLoadingKits(true);

        const response =
          await api.get(
            endpoints.materials,
            {
              params: {
                root: true,
              },
            },
          );

        const data =
          Array.isArray(response.data)
            ? response.data
            : response.data?.results ?? [];

        setKits(data);
      } catch (err) {
        console.error(
          "Erreur chargement kits :",
          err,
        );
      } finally {
        setLoadingKits(false);
      }
    };

    loadKits();
  }, [open]);

  /* =======================================================
     CHARGER LES EQUIPEMENTS EXISTANTS DU KIT
  ======================================================= */

  useEffect(() => {
    if (!open || !editing) {
      return;
    }

    let cancelled = false;

    const loadExistingEquipments =
      async () => {
        try {
          setLoadingEquipments(true);

          const response =
            await api.get(
              endpoints.materials,
              {
                params: {
                  kit_parent:
                    editing.id,
                },
              },
            );

          const data =
            Array.isArray(response.data)
              ? response.data
              : response.data?.results ?? [];

          if (cancelled) {
            return;
          }

          const mappedEquipments: EquipmentForm[] =
            data.map(
              (
                equipment: MaterielWithDetails,
              ) => ({
                id: Number(
                  equipment.id,
                ),

                nom:
                  equipment.nom ||
                  "",

                categorie:
                  getCategoryId(
                    equipment.categorie,
                  ),

                marque:
                  equipment.marque ||
                  "",

                modele:
                  equipment.modele ||
                  "",

                numero_serie:
                  equipment.numero_serie ||
                  "",

                etat:
                  equipment.etat ||
                  "bon",

                photo: null,

                photoPreview:
                  getPhotoUrl(
                    equipment.photo,
                  ),

                isExisting: true,

                removeExistingPhoto:
                  false,
              }),
            );

          setEquipments(
            mappedEquipments,
          );

          setEquipmentPage(1);

          setMaterielType(
            mappedEquipments.length > 0
              ? "kit"
              : "simple",
          );
        } catch (err) {
          if (!cancelled) {
            console.error(
              "Erreur chargement équipements :",
              err,
            );

            setEquipments([]);

            setEquipmentPage(1);

            setError(
              "Impossible de charger les équipements du kit.",
            );
          }
        } finally {
          if (!cancelled) {
            setLoadingEquipments(
              false,
            );
          }
        }
      };

    loadExistingEquipments();

    return () => {
      cancelled = true;
    };
  }, [open, editing]);

  /* =======================================================
     INITIALISATION DU FORMULAIRE
  ======================================================= */

  useEffect(() => {
    if (!open) {
      return;
    }

    if (editing) {
      setMaterielType("simple");

      setForm({
        nom:
          editing.nom || "",

        categorie:
          getCategoryId(
            editing.categorie,
          ),

        marque:
          editing.marque || "",

        modele:
          editing.modele || "",

        numero_serie:
          editing.numero_serie || "",

        etat:
          editing.etat || "bon",

        /*
         * Normalisation du statut reçu.
         */
        statut:
          normalizeStatut(
            editing.statut,
          ),
      });

      setKitParent("");

      setPhoto(null);

      setPhotoPreview(
        getPhotoUrl(
          editing.photo,
        ),
      );

      setRemoveExistingPhoto(
        false,
      );

      setDeletedEquipmentIds(
        [],
      );

      setEquipmentPage(1);
    } else {
      setMaterielType("simple");

      setForm({
        ...EMPTY_FORM,
      });

      setKitParent("");

      setEquipments([]);

      setEquipmentPage(1);

      setDeletedEquipmentIds([]);

      setPhoto(null);

      setPhotoPreview(null);

      setRemoveExistingPhoto(
        false,
      );
    }

    setFieldErrors({});
    setError("");
  }, [open, editing]);

  /* =======================================================
     CLEANUP PREVIEW PHOTO PRINCIPALE
  ======================================================= */

  useEffect(() => {
    return () => {
      if (
        photoPreview &&
        photoPreview.startsWith(
          "blob:",
        )
      ) {
        URL.revokeObjectURL(
          photoPreview,
        );
      }
    };
  }, [photoPreview]);

  /* =======================================================
     CLOSE
  ======================================================= */

  if (!open) {
    return null;
  }

  const closeForm = () => {
    if (saving) {
      return;
    }

    onClose();
  };

  /* =======================================================
     UPDATE FIELD
  ======================================================= */

  const updateField = (
    field: keyof FormState,
    value: string,
  ) => {
    setForm((previous) => ({
      ...previous,
      [field]:
        field === "statut"
          ? normalizeStatut(value)
          : value,
    }));

    setFieldErrors((previous) => ({
      ...previous,
      [field]: "",
    }));

    setError("");
  };

  /* =======================================================
     CHANGEMENT TYPE
  ======================================================= */

  const handleMaterielTypeChange = (
    type: MaterielType,
  ) => {
    setMaterielType(type);

    setFieldErrors({});
    setError("");

    setEquipmentPage(1);

    if (type !== "equipement") {
      setKitParent("");
    }

    if (
      type !== "kit" &&
      !editing
    ) {
      setEquipments([]);
    }

    if (!editing) {
      setForm((previous) => ({
        ...previous,
        statut: "disponible",
      }));
    }
  };

  /* =======================================================
     PHOTO PRINCIPALE
  ======================================================= */

  const handlePhotoChange = (
    event: ChangeEvent<HTMLInputElement>,
  ) => {
    const file =
      event.target.files?.[0] ??
      null;

    if (!file) {
      return;
    }

    const allowedTypes = [
      "image/jpeg",
      "image/png",
      "image/webp",
    ];

    if (
      !allowedTypes.includes(
        file.type,
      )
    ) {
      setFieldErrors(
        (previous) => ({
          ...previous,
          photo:
            "Format accepté : JPG, PNG ou WEBP.",
        }),
      );

      event.target.value = "";

      return;
    }

    const maxSize =
      5 * 1024 * 1024;

    if (file.size > maxSize) {
      setFieldErrors(
        (previous) => ({
          ...previous,
          photo:
            "La photo ne doit pas dépasser 5 Mo.",
        }),
      );

      event.target.value = "";

      return;
    }

    setFieldErrors(
      (previous) => ({
        ...previous,
        photo: "",
      }),
    );

    setError("");

    setPhoto(file);

    setRemoveExistingPhoto(
      false,
    );

    if (
      photoPreview?.startsWith(
        "blob:",
      )
    ) {
      URL.revokeObjectURL(
        photoPreview,
      );
    }

    const previewUrl =
      URL.createObjectURL(file);

    setPhotoPreview(
      previewUrl,
    );
  };

  /* =======================================================
     REMOVE PHOTO PRINCIPALE
  ======================================================= */

  const removePhoto = () => {
    if (
      photoPreview?.startsWith(
        "blob:",
      )
    ) {
      URL.revokeObjectURL(
        photoPreview,
      );
    }

    setPhoto(null);

    if (editing?.photo) {
      setRemoveExistingPhoto(
        true,
      );
    }

    setPhotoPreview(null);
  };

  /* =======================================================
     AJOUT EQUIPEMENT
  ======================================================= */

  const addEquipment = () => {
    const nextLength =
      equipments.length + 1;

    const nextPage =
      Math.ceil(
        nextLength /
          EQUIPMENT_PAGE_SIZE,
      );

    setEquipments(
      (previous) => [
        ...previous,
        createEquipment(),
      ],
    );

    setEquipmentPage(
      nextPage,
    );

    setError("");
  };

  /* =======================================================
     REMOVE EQUIPEMENT
  ======================================================= */

  const removeEquipment = (
    id: number,
  ) => {
    const equipment =
      equipments.find(
        (item) =>
          item.id === id,
      );

    if (!equipment) {
      return;
    }

    if (
      equipment.isExisting
    ) {
      setDeletedEquipmentIds(
        (previous) =>
          previous.includes(id)
            ? previous
            : [
                ...previous,
                id,
              ],
      );
    }

    if (
      equipment.photoPreview?.startsWith(
        "blob:",
      )
    ) {
      URL.revokeObjectURL(
        equipment.photoPreview,
      );
    }

    const nextLength =
      equipments.length - 1;

    const nextTotalPages =
      Math.max(
        1,
        Math.ceil(
          nextLength /
            EQUIPMENT_PAGE_SIZE,
        ),
      );

    setEquipments(
      (previous) =>
        previous.filter(
          (item) =>
            item.id !== id,
        ),
    );

    setEquipmentPage(
      (previous) =>
        Math.min(
          previous,
          nextTotalPages,
        ),
    );

    setError("");
  };

  /* =======================================================
     UPDATE EQUIPEMENT
  ======================================================= */

  const updateEquipment = (
    id: number,
    field:
      | "nom"
      | "categorie"
      | "marque"
      | "modele"
      | "numero_serie"
      | "etat",
    value: string,
  ) => {
    setEquipments(
      (previous) =>
        previous.map(
          (equipment) =>
            equipment.id === id
              ? {
                  ...equipment,
                  [field]:
                    value,
                }
              : equipment,
        ),
    );

    setError("");
  };

  /* =======================================================
     PHOTO EQUIPEMENT
  ======================================================= */

  const handleEquipmentPhotoChange =
    (
      id: number,
      event: ChangeEvent<HTMLInputElement>,
    ) => {
      const file =
        event.target.files?.[0] ??
        null;

      if (!file) {
        return;
      }

      const allowedTypes = [
        "image/jpeg",
        "image/png",
        "image/webp",
      ];

      if (
        !allowedTypes.includes(
          file.type,
        )
      ) {
        setError(
          "Format accepté pour une photo : JPG, PNG ou WEBP.",
        );

        event.target.value = "";

        return;
      }

      const maxSize =
        5 * 1024 * 1024;

      if (file.size > maxSize) {
        setError(
          "Une photo ne doit pas dépasser 5 Mo.",
        );

        event.target.value = "";

        return;
      }

      setEquipments(
        (previous) =>
          previous.map(
            (equipment) => {
              if (
                equipment.id !==
                id
              ) {
                return equipment;
              }

              if (
                equipment.photoPreview?.startsWith(
                  "blob:",
                )
              ) {
                URL.revokeObjectURL(
                  equipment.photoPreview,
                );
              }

              return {
                ...equipment,

                photo: file,

                photoPreview:
                  URL.createObjectURL(
                    file,
                  ),

                removeExistingPhoto:
                  false,
              };
            },
          ),
      );

      setError("");
    };

  /* =======================================================
     REMOVE PHOTO EQUIPEMENT
  ======================================================= */

  const removeEquipmentPhoto = (
    id: number,
  ) => {
    setEquipments(
      (previous) =>
        previous.map(
          (equipment) => {
            if (
              equipment.id !== id
            ) {
              return equipment;
            }

            if (
              equipment.photoPreview?.startsWith(
                "blob:",
              )
            ) {
              URL.revokeObjectURL(
                equipment.photoPreview,
              );
            }

            return {
              ...equipment,

              photo: null,

              photoPreview: null,

              removeExistingPhoto:
                Boolean(
                  equipment.isExisting,
                ),
            };
          },
        ),
    );

    setError("");
  };

  /* =======================================================
     VALIDATION PRINCIPALE
  ======================================================= */

  const validateMainForm =
    (): boolean => {
      const errors: Record<
        string,
        string
      > = {};

      if (!form.nom.trim()) {
        errors.nom =
          "Le nom est obligatoire.";
      }

      if (!form.categorie) {
        errors.categorie =
          "La catégorie est obligatoire.";
      }

      if (
        !editing &&
        materielType ===
          "equipement" &&
        !kitParent
      ) {
        errors.kitParent =
          "Sélectionnez le kit parent.";
      }

      const shouldValidateEquipments =
        (!editing &&
          materielType ===
            "kit") ||
        Boolean(editing);

      if (
        shouldValidateEquipments
      ) {
        equipments.forEach(
          (
            equipment,
            index,
          ) => {
            if (
              !equipment.nom.trim()
            ) {
              errors[
                `equipment_${index}_nom`
              ] =
                `Le nom de l'équipement ${index + 1} est obligatoire.`;
            }

            if (
              !equipment.categorie
            ) {
              errors[
                `equipment_${index}_categorie`
              ] =
                `La catégorie de l'équipement ${index + 1} est obligatoire.`;
            }
          },
        );
      }

      setFieldErrors(errors);

      return (
        Object.keys(errors)
          .length === 0
      );
    };

  /* =======================================================
     CONSTRUIRE FORMDATA PRINCIPAL
  ======================================================= */

  const buildFormData = (
    includeStatus: boolean,
    parentId?: string,
  ): FormData => {
    const formData =
      new FormData();

    formData.append(
      "nom",
      form.nom.trim(),
    );

    formData.append(
      "categorie",
      form.categorie,
    );

    formData.append(
      "marque",
      form.marque.trim(),
    );

    formData.append(
      "modele",
      form.modele.trim(),
    );

    formData.append(
      "numero_serie",
      form.numero_serie.trim(),
    );

    formData.append(
      "etat",
      form.etat,
    );

    if (includeStatus) {
      /*
       * IMPORTANT :
       * On normalise toujours la valeur
       * avant de l'envoyer au backend.
       *
       * Valeurs autorisées ici :
       * disponible
       * maintenance
       * hors_service
       */
      const normalizedStatut =
        normalizeStatut(
          form.statut,
        );

      formData.append(
        "statut",
        normalizedStatut,
      );
    }

    /*
     * Création d'un équipement
     * avec parent.
     */
    if (parentId) {
      formData.append(
        "kit_parent",
        parentId,
      );
    }

    if (photo) {
      formData.append(
        "photo",
        photo,
      );
    }

    if (
      !photo &&
      editing &&
      removeExistingPhoto
    ) {
      formData.append(
        "photo",
        "",
      );
    }

    return formData;
  };

  /* =======================================================
     CONSTRUIRE FORMDATA EQUIPEMENT
  ======================================================= */

  const buildEquipmentFormData =
    (
      equipment: EquipmentForm,
    ): FormData => {
      const formData =
        new FormData();

      formData.append(
        "nom",
        equipment.nom.trim(),
      );

      formData.append(
        "categorie",
        equipment.categorie,
      );

      formData.append(
        "marque",
        equipment.marque.trim(),
      );

      formData.append(
        "modele",
        equipment.modele.trim(),
      );

      formData.append(
        "numero_serie",
        equipment.numero_serie.trim(),
      );

      formData.append(
        "etat",
        equipment.etat,
      );

      if (equipment.photo) {
        formData.append(
          "photo",
          equipment.photo,
        );
      }

      if (
        equipment.isExisting &&
        equipment.removeExistingPhoto &&
        !equipment.photo
      ) {
        formData.append(
          "remove_photo",
          "true",
        );
      }

      return formData;
    };

  /* =======================================================
     CREATE SIMPLE
  ======================================================= */

  const createSimpleMateriel =
    async () => {
      const formData =
        buildFormData(false);

      await api.post(
        endpoints.materials,
        formData,
      );
    };

  /* =======================================================
     CREATE EQUIPEMENT
  ======================================================= */

  const createEquipmentMateriel =
    async () => {
      if (!kitParent) {
        throw new Error(
          "Le kit parent est obligatoire.",
        );
      }

      const formData =
        buildFormData(
          false,
          kitParent,
        );

      await api.post(
        `${endpoints.materials}avec-equipements/`,
        formData,
      );
    };

  /* =======================================================
     CREATE KIT + EQUIPEMENTS
  ======================================================= */

  const createKit =
    async () => {
      /*
       * 1. Création du parent.
       */
      const parentFormData =
        buildFormData(false);

      const parentResponse =
        await api.post(
          `${endpoints.materials}avec-equipements/`,
          parentFormData,
        );

      const parent =
        parentResponse.data;

      if (!parent?.id) {
        throw new Error(
          "Le kit a été créé mais son identifiant est introuvable.",
        );
      }

      for (
        const equipment of equipments
      ) {
        const equipmentFormData =
          buildFormData(
            false,
            String(parent.id),
          );

        equipmentFormData.set(
          "nom",
          equipment.nom.trim(),
        );

        equipmentFormData.set(
          "categorie",
          equipment.categorie,
        );

        equipmentFormData.set(
          "marque",
          equipment.marque.trim(),
        );

        equipmentFormData.set(
          "modele",
          equipment.modele.trim(),
        );

        equipmentFormData.set(
          "numero_serie",
          equipment.numero_serie.trim(),
        );

        equipmentFormData.set(
          "etat",
          equipment.etat,
        );

        if (equipment.photo) {
          equipmentFormData.set(
            "photo",
            equipment.photo,
          );
        }

        await api.post(
          `${endpoints.materials}avec-equipements/`,
          equipmentFormData,
        );
      }
    };

  /* =======================================================
     UPDATE EQUIPEMENTS DU KIT
  ======================================================= */

  const updateKitEquipments =
    async () => {
      if (!editing) {
        return;
      }

      for (
        const equipmentId of deletedEquipmentIds
      ) {
        await api.delete(
          `${endpoints.materials}${editing.id}/supprimer-equipement/${equipmentId}/`,
        );
      }

      for (
        const equipment of equipments
      ) {
        const formData =
          buildEquipmentFormData(
            equipment,
          );

        if (
          equipment.isExisting
        ) {
          await api.patch(
            `${endpoints.materials}${editing.id}/modifier-equipement/${equipment.id}/`,
            formData,
          );
        } else {
          await api.post(
            `${endpoints.materials}${editing.id}/ajouter-equipement/`,
            formData,
          );
        }
      }
    };

  /* =======================================================
     SUBMIT
  ======================================================= */

  const handleSubmit = async (
    event: FormEvent<HTMLFormElement>,
  ) => {
    event.preventDefault();

    setError("");
    setFieldErrors({});

    if (!validateMainForm()) {
      return;
    }

    try {
      setSaving(true);

      /* ---------------------------------------------------
         MODIFICATION
      --------------------------------------------------- */

      if (editing) {
        /*
         * Modification du matériel.
         *
         * IMPORTANT :
         * Le statut sélectionné est envoyé
         * au backend avec une valeur normalisée.
         */
        const formData =
          buildFormData(true);

        await api.patch(
          `${endpoints.materials}${editing.id}/`,
          formData,
        );

        await updateKitEquipments();

        onSuccess(
          equipments.length > 0
            ? "Matériel et équipements du kit modifiés avec succès."
            : deletedEquipmentIds.length >
                0
              ? "Matériel modifié et équipements supprimés avec succès."
              : "Matériel modifié avec succès.",
        );

        onClose();

        return;
      }

      /* ---------------------------------------------------
         CREATION
      --------------------------------------------------- */

      if (
        materielType ===
        "simple"
      ) {
        await createSimpleMateriel();

        onSuccess(
          "Matériel ajouté avec succès.",
        );
      } else if (
        materielType ===
        "equipement"
      ) {
        await createEquipmentMateriel();

        onSuccess(
          "Équipement ajouté avec succès.",
        );
      } else if (
        materielType ===
        "kit"
      ) {
        await createKit();

        onSuccess(
          equipments.length > 0
            ? `Kit et ${equipments.length} équipement(s) ajoutés avec succès.`
            : "Kit ajouté avec succès.",
        );
      }

      onClose();
    } catch (err: unknown) {
      console.error(
        "Erreur enregistrement matériel :",
        err,
      );

      const responseData =
        (
          err as {
            response?: {
              data?: unknown;
            };
          }
        )?.response?.data;

      if (
        responseData &&
        typeof responseData ===
          "object" &&
        !Array.isArray(
          responseData,
        )
      ) {
        const nextErrors: Record<
          string,
          string
        > = {};

        Object.entries(
          responseData as Record<
            string,
            unknown
          >,
        ).forEach(
          ([key, value]) => {
            if (
              Array.isArray(value)
            ) {
              nextErrors[key] =
                String(
                  value[0] ?? "",
                );
            } else if (
              typeof value ===
              "string"
            ) {
              nextErrors[key] =
                value;
            } else if (
              value &&
              typeof value ===
                "object"
            ) {
              nextErrors[key] =
                JSON.stringify(
                  value,
                );
            }
          },
        );

        if (
          Object.keys(
            nextErrors,
          ).length > 0
        ) {
          setFieldErrors(
            nextErrors,
          );
        }
      }

      const message =
        getErrorMessage(err);

      setError(message);

      onError(message);
    } finally {
      setSaving(false);
    }
  };

  /* =======================================================
     RENDER
  ======================================================= */

  return (
    <div className="modal-backdrop">
      <div
        className="modal materiel-form"
        role="dialog"
        aria-modal="true"
        aria-labelledby="materiel-form-title"
      >
        {/* =================================================
            HEADER
        ================================================= */}

        <div className="modal-head">
          <div>
            <h2 id="materiel-form-title">
              {editing
                ? "Modifier le matériel"
                : materielType ===
                    "kit"
                  ? "Ajouter un kit"
                  : materielType ===
                      "equipement"
                    ? "Ajouter un équipement"
                    : "Ajouter un matériel"}
            </h2>

            <p
              style={{
                marginTop: "5px",
              }}
            >
              {editing
                ? "Modifiez les informations du matériel et gérez les équipements du kit."
                : "Ajoutez un matériel, un kit ou un équipement à l'inventaire."}
            </p>
          </div>

          <button
            type="button"
            style={{
              marginTop: "-30px",
            }}
            className="icon-btn"
            onClick={closeForm}
            disabled={saving}
            aria-label="Fermer"
          >
            <X size={19} />
          </button>
        </div>

        {/* =================================================
            ERROR GLOBAL
        ================================================= */}

        {error && (
          <div className="error-box">
            {error}
          </div>
        )}

        {/* =================================================
            FORM
        ================================================= */}

        <form
          onSubmit={handleSubmit}
          noValidate
        >
          {/* =================================================
              TYPE DE MATERIEL
          ================================================= */}

          {!editing && (
            <div
              className="materiel-type-section"
              style={{
                marginTop: "-50px",
              }}
            >
              <div className="materiel-section-title">
                <div>
                  <strong>
                    Type de matériel
                  </strong>

                  <span>
                    Choisissez comment ce matériel
                    sera organisé.
                  </span>
                </div>
              </div>

              <div className="materiel-type-grid">
                {/* SIMPLE */}

                <button
                  type="button"
                  className={`materiel-type-card ${
                    materielType ===
                    "simple"
                      ? "active"
                      : ""
                  }`}
                  onClick={() =>
                    handleMaterielTypeChange(
                      "simple",
                    )
                  }
                  disabled={saving}
                >
                  <div className="materiel-type-icon">
                    <Package
                      size={22}
                    />
                  </div>

                  <div>
                    <strong>
                      Matériel simple
                    </strong>

                    <span>
                      Un matériel indépendant
                    </span>
                  </div>
                </button>

                {/* KIT */}

                <button
                  type="button"
                  className={`materiel-type-card ${
                    materielType ===
                    "kit"
                      ? "active"
                      : ""
                  }`}
                  onClick={() =>
                    handleMaterielTypeChange(
                      "kit",
                    )
                  }
                  disabled={saving}
                >
                  <div className="materiel-type-icon">
                    <Layers3
                      size={22}
                    />
                  </div>

                  <div>
                    <strong>
                      Kit
                    </strong>

                    <span>
                      Matériel avec plusieurs
                      équipements
                    </span>
                  </div>
                </button>

                {/* EQUIPEMENT */}

                <button
                  type="button"
                  className={`materiel-type-card ${
                    materielType ===
                    "equipement"
                      ? "active"
                      : ""
                  }`}
                  onClick={() =>
                    handleMaterielTypeChange(
                      "equipement",
                    )
                  }
                  disabled={saving}
                >
                  <div className="materiel-type-icon">
                    <Package
                      size={22}
                    />
                  </div>

                  <div>
                    <strong>
                      Équipement
                    </strong>

                    <span>
                      Élément appartenant à un kit
                    </span>
                  </div>
                </button>
              </div>
            </div>
          )}

          {/* =================================================
              KIT PARENT
          ================================================= */}

          {!editing &&
            materielType ===
              "equipement" && (
              <div
                className="materiel-kit-parent-section"
                style={{
                  marginTop: "-15px",
                }}
              >
                <label>
                  <span>
                    Kit parent
                  </span>

                  <select
                    value={
                      kitParent
                    }
                    className={
                      fieldErrors.kitParent
                        ? "input-field-error"
                        : ""
                    }
                    onChange={(
                      event,
                    ) => {
                      setKitParent(
                        event.target
                          .value,
                      );

                      setFieldErrors(
                        (previous) => ({
                          ...previous,
                          kitParent:
                            "",
                        }),
                      );
                    }}
                    disabled={
                      saving ||
                      loadingKits
                    }
                  >
                    <option value="">
                      {loadingKits
                        ? "Chargement des kits..."
                        : "Sélectionner le kit parent"}
                    </option>

                    {kits.map(
                      (kit) => (
                        <option
                          key={
                            kit.id
                          }
                          value={
                            kit.id
                          }
                        >
                          {
                            kit.nom
                          }
                        </option>
                      ),
                    )}
                  </select>

                  {fieldErrors.kitParent && (
                    <span className="field-error">
                      {
                        fieldErrors.kitParent
                      }
                    </span>
                  )}
                </label>
              </div>
            )}

          {/* =================================================
              INFORMATIONS PRINCIPALES
          ================================================= */}

          <div className="form-grid">
            {/* NOM */}

            <label>
              Nom

              <input
                type="text"
                value={
                  form.nom
                }
                className={
                  fieldErrors.nom
                    ? "input-field-error"
                    : ""
                }
                onChange={(
                  event,
                ) =>
                  updateField(
                    "nom",
                    event.target
                      .value,
                  )
                }
                placeholder="Ex : Caméra Sony FX3"
                disabled={saving}
              />

              {fieldErrors.nom && (
                <span className="field-error">
                  {
                    fieldErrors.nom
                  }
                </span>
              )}
            </label>

            {/* CATEGORIE */}

            <label>
              Catégorie

              <select
                value={
                  form.categorie
                }
                className={
                  fieldErrors.categorie
                    ? "input-field-error"
                    : ""
                }
                onChange={(
                  event,
                ) =>
                  updateField(
                    "categorie",
                    event.target
                      .value,
                  )
                }
                disabled={saving}
              >
                <option value="">
                  Sélectionner une catégorie
                </option>

                {sortedCategories.map(
                  (
                    category,
                  ) => (
                    <option
                      key={
                        category.id
                      }
                      value={
                        category.id
                      }
                    >
                      {
                        category.nom
                      }
                    </option>
                  ),
                )}
              </select>

              {fieldErrors.categorie && (
                <span className="field-error">
                  {
                    fieldErrors.categorie
                  }
                </span>
              )}
            </label>

            {/* MARQUE */}

            <label>
              Marque

              <input
                type="text"
                value={
                  form.marque
                }
                onChange={(
                  event,
                ) =>
                  updateField(
                    "marque",
                    event.target
                      .value,
                  )
                }
                placeholder="Ex : Sony"
                disabled={saving}
              />
            </label>

            {/* MODELE */}

            <label>
              Modèle

              <input
                type="text"
                value={
                  form.modele
                }
                onChange={(
                  event,
                ) =>
                  updateField(
                    "modele",
                    event.target
                      .value,
                  )
                }
                placeholder="Ex : FX3"
                disabled={saving}
              />
            </label>

            {/* NUMERO SERIE */}

            <label>
              Numéro de série

              <input
                type="text"
                value={
                  form.numero_serie
                }
                onChange={(
                  event,
                ) =>
                  updateField(
                    "numero_serie",
                    event.target
                      .value,
                  )
                }
                placeholder="Numéro de série"
                disabled={saving}
              />
            </label>

            {/* ETAT */}

            <label>
              État

              <select
                value={
                  form.etat
                }
                onChange={(
                  event,
                ) =>
                  updateField(
                    "etat",
                    event.target
                      .value,
                  )
                }
                disabled={saving}
              >
                {ETAT_OPTIONS.map(
                  (
                    option,
                  ) => (
                    <option
                      key={
                        option.value
                      }
                      value={
                        option.value
                      }
                    >
                      {
                        option.label
                      }
                    </option>
                  ),
                )}
              </select>
            </label>

            {/* STATUT */}

            {editing && (
              <label>
                Statut

                <select
                  value={normalizeStatut(
                    form.statut,
                  )}
                  onChange={(
                    event,
                  ) =>
                    updateField(
                      "statut",
                      event.target
                        .value,
                    )
                  }
                  disabled={
                    saving
                  }
                >
                  {STATUT_OPTIONS.map(
                    (
                      option,
                    ) => (
                      <option
                        key={
                          option.value
                        }
                        value={
                          option.value
                        }
                      >
                        {
                          option.label
                        }
                      </option>
                    ),
                  )}
                </select>
              </label>
            )}
          </div>

          {/* =================================================
              EQUIPEMENTS DU KIT
          ================================================= */}

          {(
            !editing &&
              materielType ===
                "kit"
          ) ||
          Boolean(
            editing,
          ) ? (
            <section className="kit-equipment-section">
              <div className="kit-equipment-header">
                <div>
                  <div className="materiel-section-title">
                    <div>
                      <strong>
                        Équipements du kit
                      </strong>

                      <span>
                        {editing
                          ? "Modifiez, ajoutez ou supprimez les équipements de ce kit."
                          : "Ajoutez les éléments qui appartiennent à ce kit."}
                      </span>
                    </div>
                  </div>
                </div>

                <button
                  type="button"
                  className="btn btn-secondary kit-add-equipment"
                  onClick={
                    addEquipment
                  }
                  disabled={
                    saving ||
                    loadingEquipments
                  }
                >
                  <Plus
                    size={17}
                  />

                  Ajouter un équipement
                </button>
              </div>

              {/* LOADING */}

              {editing &&
                loadingEquipments && (
                  <div className="kit-equipment-empty">
                    <Package
                      size={24}
                    />

                    <div>
                      <strong>
                        Chargement des équipements...
                      </strong>

                      <span>
                        Récupération des équipements
                        enregistrés dans ce kit.
                      </span>
                    </div>
                  </div>
                )}

              {/* EMPTY */}

              {!loadingEquipments &&
                equipments.length ===
                  0 && (
                  <div className="kit-equipment-empty">
                    <Package
                      size={24}
                    />

                    <div>
                      <strong>
                        Aucun équipement
                      </strong>

                      <span>
                        {editing
                          ? "Ajoutez un équipement pour commencer à composer ce kit."
                          : "Vous pouvez ajouter les équipements qui composent ce kit."}
                      </span>
                    </div>
                  </div>
                )}

              {/* EQUIPMENTS */}

              {!loadingEquipments &&
                visibleEquipments.map(
                  (
                    equipment,
                    visibleIndex,
                  ) => {
                    const index =
                      equipmentStartIndex +
                      visibleIndex;

                    return (
                      <div
                        key={
                          equipment.id
                        }
                        className="equipment-card"
                      >
                        {/* HEADER */}

                        <div className="equipment-card-header">
                          <div>
                            <span className="equipment-number">
                              Équipement{" "}
                              {index +
                                1}
                              {equipment.isExisting
                                ? " · existant"
                                : " · nouveau"}
                            </span>

                            <strong>
                              {equipment.nom.trim() ||
                                "Nouvel équipement"}
                            </strong>
                          </div>

                          <button
                            type="button"
                            className="icon-btn equipment-remove"
                            onClick={() =>
                              removeEquipment(
                                equipment.id,
                              )
                            }
                            disabled={
                              saving
                            }
                            title="Supprimer cet équipement"
                            aria-label="Supprimer cet équipement"
                          >
                            <Trash2
                              size={
                                17
                              }
                            />
                          </button>
                        </div>

                        {/* FIELDS */}

                        <div className="form-grid equipment-form-grid">
                          {/* NOM */}

                          <label>
                            Nom

                            <input
                              type="text"
                              value={
                                equipment.nom
                              }
                              className={
                                fieldErrors[
                                  `equipment_${index}_nom`
                                ]
                                  ? "input-field-error"
                                  : ""
                              }
                              onChange={(
                                event,
                              ) =>
                                updateEquipment(
                                  equipment.id,
                                  "nom",
                                  event
                                    .target
                                    .value,
                                )
                              }
                              placeholder="Ex : Batterie NP-FZ100"
                              disabled={
                                saving
                              }
                            />

                            {fieldErrors[
                              `equipment_${index}_nom`
                            ] && (
                              <span className="field-error">
                                {
                                  fieldErrors[
                                    `equipment_${index}_nom`
                                  ]
                                }
                              </span>
                            )}
                          </label>

                          {/* CATEGORIE */}

                          <label>
                            Catégorie

                            <select
                              value={
                                equipment.categorie
                              }
                              className={
                                fieldErrors[
                                  `equipment_${index}_categorie`
                                ]
                                  ? "input-field-error"
                                  : ""
                              }
                              onChange={(
                                event,
                              ) =>
                                updateEquipment(
                                  equipment.id,
                                  "categorie",
                                  event
                                    .target
                                    .value,
                                )
                              }
                              disabled={
                                saving
                              }
                            >
                              <option value="">
                                Sélectionner une catégorie
                              </option>

                              {sortedCategories.map(
                                (
                                  category,
                                ) => (
                                  <option
                                    key={
                                      category.id
                                    }
                                    value={
                                      category.id
                                    }
                                  >
                                    {
                                      category.nom
                                    }
                                  </option>
                                ),
                              )}
                            </select>

                            {fieldErrors[
                              `equipment_${index}_categorie`
                            ] && (
                              <span className="field-error">
                                {
                                  fieldErrors[
                                    `equipment_${index}_categorie`
                                  ]
                                }
                              </span>
                            )}
                          </label>

                          {/* MARQUE */}

                          <label>
                            Marque

                            <input
                              type="text"
                              value={
                                equipment.marque
                              }
                              onChange={(
                                event,
                              ) =>
                                updateEquipment(
                                  equipment.id,
                                  "marque",
                                  event
                                    .target
                                    .value,
                                )
                              }
                              placeholder="Ex : Sony"
                              disabled={
                                saving
                              }
                            />
                          </label>

                          {/* MODELE */}

                          <label>
                            Modèle

                            <input
                              type="text"
                              value={
                                equipment.modele
                              }
                              onChange={(
                                event,
                              ) =>
                                updateEquipment(
                                  equipment.id,
                                  "modele",
                                  event
                                    .target
                                    .value,
                                )
                              }
                              placeholder="Ex : NP-FZ100"
                              disabled={
                                saving
                              }
                            />
                          </label>

                          {/* NUMERO SERIE */}

                          <label>
                            Numéro de série

                            <input
                              type="text"
                              value={
                                equipment.numero_serie
                              }
                              onChange={(
                                event,
                              ) =>
                                updateEquipment(
                                  equipment.id,
                                  "numero_serie",
                                  event
                                    .target
                                    .value,
                                )
                              }
                              placeholder="Numéro de série"
                              disabled={
                                saving
                              }
                            />
                          </label>

                          {/* ETAT */}

                          <label>
                            État

                            <select
                              value={
                                equipment.etat
                              }
                              onChange={(
                                event,
                              ) =>
                                updateEquipment(
                                  equipment.id,
                                  "etat",
                                  event
                                    .target
                                    .value,
                                )
                              }
                              disabled={
                                saving
                              }
                            >
                              {ETAT_OPTIONS.map(
                                (
                                  option,
                                ) => (
                                  <option
                                    key={
                                      option.value
                                    }
                                    value={
                                      option.value
                                    }
                                  >
                                    {
                                      option.label
                                    }
                                  </option>
                                ),
                              )}
                            </select>
                          </label>

                          {/* PHOTO EQUIPEMENT */}

                          <label className="equipment-photo-field">
                            Photo (facultative)

                            <input
                              type="file"
                              accept="image/jpeg,image/png,image/webp"
                              onChange={(
                                event,
                              ) =>
                                handleEquipmentPhotoChange(
                                  equipment.id,
                                  event,
                                )
                              }
                              disabled={
                                saving
                              }
                            />

                            {equipment.photoPreview && (
                              <div className="equipment-photo-preview">
                                <img
                                  src={
                                    equipment.photoPreview
                                  }
                                  alt={`Aperçu ${equipment.nom || "équipement"}`}
                                />

                                <button
                                  type="button"
                                  className="materiel-photo-remove"
                                  onClick={() =>
                                    removeEquipmentPhoto(
                                      equipment.id,
                                    )
                                  }
                                  disabled={
                                    saving
                                  }
                                  title="Supprimer la photo"
                                  aria-label="Supprimer la photo"
                                >
                                  <X
                                    size={
                                      16
                                    }
                                  />
                                </button>
                              </div>
                            )}

                            {!equipment.photoPreview && (
                              <div className="materiel-photo-empty">
                                <Image
                                  size={
                                    17
                                  }
                                />

                                <span>
                                  Aucune photo sélectionnée
                                </span>
                              </div>
                            )}
                          </label>
                        </div>
                      </div>
                    );
                  },
                )}

              {/* =================================================
                  PAGINATION EQUIPEMENTS
              ================================================= */}

              {!loadingEquipments &&
                equipments.length >
                  EQUIPMENT_PAGE_SIZE && (
                  <div
                    className="kit-equipment-pagination"
                    aria-label="Pagination des équipements"
                  >
                    {/* PRECEDENT */}

                    <button
                      type="button"
                      onClick={() =>
                        setEquipmentPage(
                          (previous) =>
                            Math.max(
                              1,
                              previous -
                                1,
                            ),
                        )
                      }
                      disabled={
                        saving ||
                        safeEquipmentPage ===
                          1
                      }
                      aria-label="Page précédente"
                    >
                      <ChevronLeft
                        size={15}
                      />

                      <span>
                        Précédent
                      </span>
                    </button>

                    {/* INFO */}

                    <div className="kit-equipment-pagination-info">
                      <span>
                        Page{" "}
                      </span>

                      <span className="kit-equipment-pagination-current">
                        {
                          safeEquipmentPage
                        }
                      </span>

                      <span>
                        {" "}
                        /{" "}
                        {
                          totalEquipmentPages
                        }
                      </span>
                    </div>

                    {/* SUIVANT */}

                    <button
                      type="button"
                      onClick={() =>
                        setEquipmentPage(
                          (previous) =>
                            Math.min(
                              totalEquipmentPages,
                              previous +
                                1,
                            ),
                        )
                      }
                      disabled={
                        saving ||
                        safeEquipmentPage ===
                          totalEquipmentPages
                      }
                      aria-label="Page suivante"
                    >
                      <span>
                        Suivant
                      </span>

                      <ChevronRight
                        size={15}
                      />
                    </button>
                  </div>
                )}
            </section>
          ) : null}

          {/* =================================================
              PHOTO PRINCIPALE
          ================================================= */}

          <div className="materiel-photo-section">
            <label className="photo-field">
              <span>
                Photo (facultative)
              </span>

              <input
                type="file"
                accept="image/jpeg,image/png,image/webp"
                onChange={
                  handlePhotoChange
                }
                disabled={saving}
              />

              {fieldErrors.photo && (
                <span className="field-error">
                  {
                    fieldErrors.photo
                  }
                </span>
              )}

              {photoPreview && (
                <div className="materiel-photo-preview">
                  <img
                    src={
                      photoPreview
                    }
                    alt="Aperçu du matériel"
                  />

                  <button
                    type="button"
                    onClick={
                      removePhoto
                    }
                    disabled={
                      saving
                    }
                    aria-label="Supprimer la photo"
                    title="Supprimer la photo"
                    className="materiel-photo-remove"
                  >
                    <X
                      size={16}
                    />
                  </button>
                </div>
              )}

              {!photoPreview && (
                <div className="materiel-photo-empty">
                  <Image
                    size={17}
                  />

                  <span>
                    Aucune photo sélectionnée
                  </span>
                </div>
              )}
            </label>
          </div>

          {/* =================================================
              ACTIONS
          ================================================= */}

          <div className="modal-actions">
            <button
              type="button"
              className="btn btn-secondary"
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
              className="btn btn-primary"
              disabled={
                saving ||
                loadingEquipments
              }
            >
              {saving
                ? "Enregistrement..."
                : editing
                  ? "Enregistrer"
                  : materielType ===
                      "kit"
                    ? "Ajouter le kit"
                    : materielType ===
                        "equipement"
                      ? "Ajouter l'équipement"
                      : "Ajouter"}
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}