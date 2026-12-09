import { useEffect, useMemo, useState } from "react";
import {
  Activity,
  ArrowDown,
  ArrowUp,
  Check,
  ChevronDown,
  ChevronsUpDown,
  LogIn,
  Pencil,
  Search,
  X,
} from "lucide-react";
import Sidebar from "../../components/Sidebar";
import { getAccessToken } from "../../services/authService";
import { chargerActivites, chargerTypesEvenement } from "../../services/journalUserService";
// Même feuille de style que la liste des journaux : le tableau est identique.
import styles from "../ListeJournal/ListeJournal.module.css";
import extra from "./Activites.module.css";

// Événements chargés d'un coup (les plus récents) ; l'affichage se fait ensuite par pages.
const TAILLE_CHARGEMENT = 100;
const PAGE = 10;

const LIBELLES_CIBLE = {
  USER: "Utilisateur",
  ARTICLE: "Article",
  JOURNAL: "Journal",
  COMMANDE: "Commande",
  LIGNE_PICKING: "Ligne de picking",
  PICKING: "Picking",
  RACK: "Rack",
  EMPLACEMENT: "Emplacement",
  SOCIETE: "Société",
  UNITE: "Unité",
  TYPE_PRODUIT: "Type de produit",
  TYPE_CONDITIONNEMENT: "Type de conditionnement",
  CONDITIONNEMENT: "Conditionnement",
  PALETTE: "Capacité palette",
  TYPE_MOUVEMENT: "Type de mouvement",
  STATUT: "Statut",
};

const FILTRES_VIDES = { userId: "", type: "", depuis: "", jusqua: "" };

const normaliser = (valeur) =>
  String(valeur ?? "")
    .normalize("NFD")
    .replace(/[̀-ͯ]/g, "")
    .trim()
    .toUpperCase();

const majuscule = (texte) => String(texte ?? "").charAt(0).toUpperCase() + String(texte ?? "").slice(1);

const formaterDate = (valeur) => {
  const date = new Date(valeur);
  if (Number.isNaN(date.getTime())) return "";
  return date.toLocaleString("fr-FR", {
    day: "2-digit",
    month: "2-digit",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
  });
};

// Couleur et icône d'une action, comme le statut d'un journal :
// vert = fait aboutir, orange = modifie, rouge = supprime ou échoue.
function apparenceAction(type) {
  const code = String(type ?? "");
  if (code === "CONNEXION_ECHOUEE" || code.endsWith("_SUPPRIME") || code === "AUCUN_PRODUIT_DECLARE")
    return { tone: "danger", icon: X };
  if (code === "CONNEXION_REUSSIE" || code === "DECONNEXION") return { tone: "neutral", icon: LogIn };
  if (code.endsWith("_MODIFIE") || code.endsWith("_CHANGEE") || code === "MODIFICATION_DEMANDEE"
    || code === "MOT_DE_PASSE_REINITIALISE" || code === "STOCK_REAJUSTE")
    return { tone: "warning", icon: Pencil };
  if (code.endsWith("_CREE") || code.endsWith("_CREEE") || code.endsWith("_VALIDEE") || code.endsWith("_VALIDE")
    || code === "SORTIE_CONFIRMEE" || code === "PRODUIT_RANGE" || code === "PARTICIPATION_TERMINEE")
    return { tone: "success", icon: Check };
  return { tone: "progress", icon: Activity };
}

const VALEURS_TRI = {
  date: (ligne) => ligne.dateBrute,
  utilisateur: (ligne) => normaliser(ligne.utilisateur),
  action: (ligne) => normaliser(ligne.action),
  cible: (ligne) => normaliser(ligne.cible),
};

const echapperCsv = (valeur) => `"${String(valeur ?? "").replaceAll('"', '""')}"`;

function EnTeteTriable({ cle, tri, onTri, children }) {
  const actif = tri.cle === cle;
  const Icone = !actif ? ChevronsUpDown : tri.sens === 1 ? ArrowUp : ArrowDown;
  return (
    <th aria-sort={!actif ? "none" : tri.sens === 1 ? "ascending" : "descending"}>
      <button className={styles.sortButton} onClick={() => onTri(cle)} type="button">
        {children}
        <Icone aria-hidden="true" size={14} />
      </button>
    </th>
  );
}

/**
 * Nouvelle version (test) du journal d'activité : même contenu et mêmes filtres
 * que /activites, avec le tableau de la liste des journaux. Réservé aux
 * administrateurs (le serveur refuse les autres).
 */
function Activites() {
  const springUrl = import.meta.env.VITE_SPRING_URL;

  const [filtres, setFiltres] = useState(FILTRES_VIDES);
  const [types, setTypes] = useState([]);
  const [utilisateurs, setUtilisateurs] = useState([]);
  const [recherche, setRecherche] = useState("");
  const [tri, setTri] = useState({ cle: "date", sens: -1 });
  const [visibles, setVisibles] = useState(PAGE);

  // Résultat de la dernière recherche, avec les filtres qui l'ont produit :
  // tant qu'ils diffèrent des filtres actuels, une recherche est en cours.
  const cleFiltres = JSON.stringify(filtres);
  const [resultat, setResultat] = useState({ cle: null, elements: [], total: 0, erreur: "" });
  const sessionAbsente = !getAccessToken();
  const chargement = !sessionAbsente && resultat.cle !== cleFiltres;
  const erreur = sessionAbsente ? "Connectez-vous pour consulter le journal d'activité." : resultat.erreur;

  // Listes des filtres : types d'événement et comptes utilisateurs.
  useEffect(() => {
    if (!getAccessToken()) return;

    chargerTypesEvenement(springUrl)
      .then((liste) => setTypes(Array.isArray(liste) ? liste : []))
      .catch(() => {});

    fetch(`${springUrl}/user`, {
      headers: { Accept: "application/json", Authorization: `Bearer ${getAccessToken()}` },
    })
      .then((reponse) => (reponse.ok ? reponse.json() : []))
      .then((liste) => setUtilisateurs(Array.isArray(liste) ? liste : []))
      .catch(() => {});
  }, [springUrl]);

  // Recherche : relancée à chaque changement de filtre ; le résultat n'est gardé
  // que s'il correspond encore aux filtres affichés.
  useEffect(() => {
    if (!getAccessToken()) return undefined;

    let actif = true;
    chargerActivites(springUrl, { ...JSON.parse(cleFiltres), taille: TAILLE_CHARGEMENT })
      .then((reponse) => {
        if (!actif) return;
        setResultat({ cle: cleFiltres, elements: reponse.elements ?? [], total: reponse.total ?? 0, erreur: "" });
      })
      .catch((requestError) => {
        if (!actif) return;
        setResultat({
          cle: cleFiltres,
          elements: [],
          total: 0,
          erreur: requestError instanceof Error ? requestError.message : "Impossible de se connecter au serveur.",
        });
      });

    return () => {
      actif = false;
    };
  }, [springUrl, cleFiltres]);

  const changerFiltre = (evenement) => {
    const { name, value } = evenement.target;
    setFiltres((actuels) => ({ ...actuels, [name]: value }));
    setVisibles(PAGE);
  };

  // Une ligne = un événement mis en forme pour le tableau.
  const lignes = useMemo(
    () =>
      resultat.elements.map((activite) => ({
        id: activite.id,
        dateBrute: activite.date ?? "",
        date: formaterDate(activite.date),
        utilisateur: activite.matricule ? activite.matricule : activite.utilisateur,
        nom: activite.matricule ? activite.utilisateur : "",
        type: activite.type,
        action: majuscule(activite.libelleType),
        cible: activite.cibleType ? LIBELLES_CIBLE[activite.cibleType] ?? activite.cibleType : "",
        cibleId: activite.cibleId,
        details: activite.details ?? "",
      })),
    [resultat.elements],
  );

  const resultats = useMemo(() => {
    const texte = normaliser(recherche);
    const filtrees = texte
      ? lignes.filter((ligne) =>
          normaliser([ligne.date, ligne.utilisateur, ligne.action, ligne.cible, ligne.details].join(" ")).includes(texte),
        )
      : lignes;

    const valeur = VALEURS_TRI[tri.cle];
    return [...filtrees].sort((a, b) => {
      const va = valeur(a);
      const vb = valeur(b);
      return (va > vb ? 1 : va < vb ? -1 : 0) * tri.sens;
    });
  }, [lignes, recherche, tri]);

  const trierColonne = (cle) => {
    setTri((actuel) => (actuel.cle === cle ? { cle, sens: actuel.sens * -1 } : { cle, sens: 1 }));
  };

  const aDesFiltres = Object.values(filtres).some(Boolean);

  const exporter = () => {
    const entetes = ["Date", "Utilisateur", "Action", "Cible", "Détails"];
    const corps = resultats.map((ligne) => [
      ligne.date,
      ligne.utilisateur,
      ligne.action,
      ligne.cible ? `${ligne.cible}${ligne.cibleId ? ` n° ${ligne.cibleId}` : ""}` : "",
      ligne.details,
    ]);
    const contenu = [entetes, ...corps].map((ligne) => ligne.map(echapperCsv).join(";")).join("\r\n");

    // Un BOM en tête : Excel lit alors correctement les accents.
    const fichier = new Blob([String.fromCharCode(0xfeff), contenu], { type: "text/csv;charset=utf-8" });
    const adresse = URL.createObjectURL(fichier);
    const lien = document.createElement("a");
    lien.href = adresse;
    lien.download = "activites.csv";
    document.body.appendChild(lien);
    lien.click();
    lien.remove();
    URL.revokeObjectURL(adresse);
  };

  const reinitialiser = () => {
    setFiltres(FILTRES_VIDES);
    setRecherche("");
    setVisibles(PAGE);
  };

  return (
    <div className={styles.shell}>
      <Sidebar />
      <main className={styles.page}>
        <header className={styles.heading}>
          <h1>Activités</h1>
          <button className={styles.primary} onClick={exporter} type="button">
            Exporter
          </button>
        </header>

        <div className={styles.toolbar}>
          <div className={`${styles.filters} ${extra.filtres}`}>
            <label className={styles.select}>
              <span className={styles.srOnly}>Filtrer par utilisateur</span>
              <select name="userId" onChange={changerFiltre} value={filtres.userId}>
                <option value="">Utilisateur</option>
                {utilisateurs.map((utilisateur) => (
                  <option key={utilisateur.id} value={utilisateur.id}>
                    {utilisateur.matricule} — {utilisateur.username}
                  </option>
                ))}
              </select>
              <ChevronDown aria-hidden="true" size={18} />
            </label>

            <label className={styles.select}>
              <span className={styles.srOnly}>Filtrer par action</span>
              <select name="type" onChange={changerFiltre} value={filtres.type}>
                <option value="">Action</option>
                {types.map((type) => (
                  <option key={type.code} value={type.code}>
                    {majuscule(type.libelle)}
                  </option>
                ))}
              </select>
              <ChevronDown aria-hidden="true" size={18} />
            </label>

            <label className={extra.date}>
              <span>Du</span>
              <input
                aria-label="Depuis le"
                max={filtres.jusqua || undefined}
                name="depuis"
                onChange={changerFiltre}
                type="date"
                value={filtres.depuis}
              />
            </label>

            <label className={extra.date}>
              <span>Au</span>
              <input
                aria-label="Jusqu'au"
                min={filtres.depuis || undefined}
                name="jusqua"
                onChange={changerFiltre}
                type="date"
                value={filtres.jusqua}
              />
            </label>

            {(aDesFiltres || recherche) && (
              <button className={extra.reinitialiser} onClick={reinitialiser} type="button">
                Réinitialiser
              </button>
            )}
          </div>

          <label className={styles.search}>
            <Search aria-hidden="true" size={18} />
            <input
              aria-label="Rechercher dans les activités"
              onChange={(event) => {
                setRecherche(event.target.value);
                setVisibles(PAGE);
              }}
              placeholder="Rechercher"
              type="search"
              value={recherche}
            />
          </label>
        </div>

        {erreur && (
          <p className={styles.error} role="alert">
            {erreur}
          </p>
        )}

        <div className={styles.tableScroll}>
          <table className={styles.table}>
            <thead>
              <tr>
                <EnTeteTriable cle="action" onTri={trierColonne} tri={tri}>
                  Action
                </EnTeteTriable>
                <EnTeteTriable cle="utilisateur" onTri={trierColonne} tri={tri}>
                  Utilisateur
                </EnTeteTriable>
                <EnTeteTriable cle="cible" onTri={trierColonne} tri={tri}>
                  Cible
                </EnTeteTriable>
                <th>Détails</th>
                <EnTeteTriable cle="date" onTri={trierColonne} tri={tri}>
                  Date
                </EnTeteTriable>
              </tr>
            </thead>
            <tbody>
              {chargement ? (
                <tr>
                  <td className={styles.empty} colSpan={5}>
                    Chargement des activités…
                  </td>
                </tr>
              ) : resultats.length === 0 ? (
                <tr>
                  <td className={styles.empty} colSpan={5}>
                    Aucune activité ne correspond à ces filtres.
                  </td>
                </tr>
              ) : (
                resultats.slice(0, visibles).map((ligne) => <LigneActivite key={ligne.id} ligne={ligne} />)
              )}
            </tbody>
          </table>
        </div>

        {!chargement && resultats.length > visibles && (
          <button className={styles.loadMore} onClick={() => setVisibles((n) => n + PAGE)} type="button">
            Afficher plus
            <ChevronDown aria-hidden="true" size={18} />
          </button>
        )}

        {resultat.total > resultat.elements.length && (
          <p className={extra.note}>
            Les {resultat.elements.length} événements les plus récents sur {resultat.total}. Affinez les filtres pour
            voir les autres.
          </p>
        )}
      </main>
    </div>
  );
}

/** Une activité, présentée comme une ligne de la liste des journaux. */
function LigneActivite({ ligne }) {
  const { tone, icon: Icone } = apparenceAction(ligne.type);

  return (
    <tr>
      <td>
        <div className={styles.identity}>
          <span className={`${styles.thumb} ${styles[tone]}`}>
            <Icone aria-hidden="true" size={18} />
          </span>
          <div>
            <strong>{ligne.action || "—"}</strong>
            <small>#{ligne.id}</small>
          </div>
        </div>
      </td>
      <td>
        <span className={styles.primaryText}>{ligne.utilisateur || "Système"}</span>
        {ligne.nom && <small className={styles.subText}>{ligne.nom}</small>}
      </td>
      <td>
        {ligne.cible ? (
          <>
            <span className={styles.primaryText}>{ligne.cible}</span>
            {ligne.cibleId && <small className={styles.subText}>n° {ligne.cibleId}</small>}
          </>
        ) : (
          <span className={styles.muted}>--</span>
        )}
      </td>
      <td>
        {ligne.details ? (
          <span className={`${styles.document} ${extra.details}`} title={ligne.details}>
            {ligne.details}
          </span>
        ) : (
          <span className={styles.muted}>--</span>
        )}
      </td>
      <td className={`${styles.number} ${extra.dateCellule}`}>{ligne.date}</td>
    </tr>
  );
}

export default Activites;
