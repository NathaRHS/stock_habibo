import { useEffect, useState } from "react";
import { Download, ExternalLink, FileText, Search } from "lucide-react";
import PageLayout from "../components/PageLayout";
import Button from "../components/Button";
import { getAccessToken } from "../services/authService";
import { requeteJson } from "../services/affectationStockService";
import "./css/Documents.css";

const springUrl = import.meta.env.VITE_SPRING_URL;
const TAILLE_PAGE = 20;

// Les catégories, regroupées par utilité. Les clés sont celles du serveur.
const GROUPES = [
  {
    titre: "Pièces jointes",
    categories: [
      { cle: "PIECE_ENTREE", libelle: "Bons fournisseurs", aide: "Joints à la création des entrées" },
      { cle: "PIECE_SORTIE", libelle: "Bons clients", aide: "Joints à la création des sorties" },
      { cle: "BON_LIVRAISON", libelle: "Bons de livraison", aide: "Signés par le client, joints à la validation des sorties" },
    ],
  },
  {
    titre: "Documents générés",
    categories: [
      { cle: "BON_COMMANDE", libelle: "Bons de commande", aide: "Produits commandés par sortie" },
      { cle: "BON_RESTE", libelle: "Bons de reste", aide: "Ce qui n'a pas pu être servi" },
      { cle: "BON_ECART", libelle: "Bons d'écart", aide: "Entrées différentes du bon fournisseur" },
      { cle: "RAPPORT_INVENTAIRE", libelle: "Rapports d'inventaire", aide: "Comptages et écarts" },
    ],
  },
];

const TOUTES = GROUPES.flatMap((groupe) => groupe.categories);

const formaterDate = (valeur) =>
  valeur
    ? new Date(valeur).toLocaleDateString("fr-FR", {
        day: "2-digit",
        month: "2-digit",
        year: "numeric",
      })
    : "—";

// Le fichier n'est récupéré qu'au clic, avec le jeton.
async function recupererFichier(lien) {
  const response = await fetch(`${springUrl}${lien}`, {
    headers: { Authorization: `Bearer ${getAccessToken()}` },
  });
  if (!response.ok) {
    let message = `Document indisponible (${response.status}).`;
    try {
      const erreur = await response.json();
      if (erreur.message) message = erreur.message;
    } catch {
      // Pas de JSON : on garde le message par défaut.
    }
    throw new Error(message);
  }
  return URL.createObjectURL(await response.blob());
}

function Documents() {
  const [categorie, setCategorie] = useState("PIECE_ENTREE");
  const [compteurs, setCompteurs] = useState({});
  const [recherche, setRecherche] = useState("");
  const [rechercheAppliquee, setRechercheAppliquee] = useState("");
  const [documents, setDocuments] = useState([]);
  const [page, setPage] = useState(0);
  const [suivante, setSuivante] = useState(false);
  const [total, setTotal] = useState(0);
  const [chargement, setChargement] = useState(false);
  const [erreur, setErreur] = useState("");

  // Compteurs du menu : une petite requête au chargement de la page.
  useEffect(() => {
    requeteJson(`${springUrl}/documents/compteurs`)
      .then(setCompteurs)
      .catch(() => setCompteurs({}));
  }, []);

  // La recherche part 300 ms après la dernière frappe.
  useEffect(() => {
    const minuteur = setTimeout(() => setRechercheAppliquee(recherche.trim()), 300);
    return () => clearTimeout(minuteur);
  }, [recherche]);

  // Première page de la catégorie choisie.
  useEffect(() => {
    let annule = false;
    async function charger() {
      setChargement(true);
      setErreur("");
      try {
        const reponse = await requeteJson(adresse(categorie, rechercheAppliquee, 0));
        if (annule) return;
        setDocuments(reponse.documents);
        setPage(0);
        setSuivante(reponse.suivante);
        setTotal(reponse.total);
      } catch (e) {
        if (!annule) {
          setDocuments([]);
          setErreur(e.message || "Impossible de charger les documents.");
        }
      } finally {
        if (!annule) setChargement(false);
      }
    }
    charger();
    return () => {
      annule = true;
    };
  }, [categorie, rechercheAppliquee]);

  function adresse(cle, texte, numeroPage) {
    const parametres = new URLSearchParams({
      categorie: cle,
      page: String(numeroPage),
      taille: String(TAILLE_PAGE),
    });
    if (texte) parametres.set("recherche", texte);
    return `${springUrl}/documents?${parametres}`;
  }

  async function chargerPlus() {
    setChargement(true);
    try {
      const reponse = await requeteJson(adresse(categorie, rechercheAppliquee, page + 1));
      setDocuments((actuels) => [...actuels, ...reponse.documents]);
      setPage(reponse.page);
      setSuivante(reponse.suivante);
    } catch (e) {
      setErreur(e.message || "Impossible de charger la suite.");
    } finally {
      setChargement(false);
    }
  }

  async function ouvrir(document) {
    // La fenêtre est ouverte tout de suite (sinon le navigateur la bloque),
    // puis reçoit le fichier une fois téléchargé.
    const fenetre = window.open("", "_blank");
    try {
      setErreur("");
      const url = await recupererFichier(document.lien);
      if (fenetre) fenetre.location.href = url;
      else telechargerDepuis(url, document.nomFichier);
    } catch (e) {
      fenetre?.close();
      setErreur(e.message);
    }
  }

  async function telecharger(document) {
    try {
      setErreur("");
      const url = await recupererFichier(document.lien);
      telechargerDepuis(url, document.nomFichier);
    } catch (e) {
      setErreur(e.message);
    }
  }

  function telechargerDepuis(url, nomFichier) {
    const lien = window.document.createElement("a");
    lien.href = url;
    lien.download = nomFichier;
    lien.click();
    setTimeout(() => URL.revokeObjectURL(url), 60_000);
  }

  const categorieChoisie = TOUTES.find((element) => element.cle === categorie);

  return (
    <PageLayout
      breadcrumb="Opérations / Documents"
      kicker="Opérations"
      title="Documents"
      description="Toutes les pièces jointes et les PDF de l'application, rangés par utilité."
    >
      <div className="documents">
        <nav className="documents-menu" aria-label="Catégories de documents">
          {GROUPES.map((groupe) => (
            <div className="documents-groupe" key={groupe.titre}>
              <p className="documents-groupe-titre">{groupe.titre}</p>
              {groupe.categories.map((element) => (
                <button
                  className={`documents-categorie${element.cle === categorie ? " documents-categorie--active" : ""}`}
                  key={element.cle}
                  onClick={() => setCategorie(element.cle)}
                  type="button"
                >
                  <span>{element.libelle}</span>
                  <span className="documents-compteur">{compteurs[element.cle] ?? "·"}</span>
                </button>
              ))}
            </div>
          ))}
        </nav>

        <section className="documents-liste">
          <header className="documents-entete">
            <div>
              <h2>{categorieChoisie?.libelle}</h2>
              <p>{categorieChoisie?.aide}</p>
            </div>
            <label className="documents-recherche">
              <Search size={16} />
              <input
                type="search"
                placeholder="Référence, client, fournisseur"
                value={recherche}
                onChange={(event) => setRecherche(event.target.value)}
              />
            </label>
          </header>

          {erreur && (
            <p className="layout-message layout-message--error" role="alert">
              {erreur}
            </p>
          )}

          {!documents.length && !chargement ? (
            <p className="documents-vide">Aucun document.</p>
          ) : (
            <ul className="documents-lignes">
              {documents.map((document) => (
                <li className="documents-ligne" key={`${document.categorie}-${document.journalId}`}>
                  <FileText className="documents-icone" size={20} />
                  <div className="documents-infos">
                    <strong>{document.reference}</strong>
                    <span>
                      {[
                        document.tiers,
                        document.referenceOrigine && `reprend ${document.referenceOrigine}`,
                        formaterDate(document.dateCreation),
                        document.statut,
                      ]
                        .filter(Boolean)
                        .join(" · ")}
                    </span>
                  </div>
                  <div className="documents-actions">
                    <Button variant="secondary" onClick={() => ouvrir(document)}>
                      <ExternalLink size={15} />
                      Ouvrir
                    </Button>
                    <Button
                      
                      variant="secondary"
                      aria-label={`Télécharger ${document.nomFichier}`}
                      onClick={() => telecharger(document)}
                    >
                      <Download size={15} />
                    </Button>
                  </div>
                </li>
              ))}
            </ul>
          )}

          <footer className="documents-pied">
            <span>
              {documents.length} sur {total}
            </span>
            {suivante && (
              <Button variant="secondary" loading={chargement} onClick={chargerPlus}>
                Charger plus
              </Button>
            )}
            {chargement && !suivante && <span>Chargement…</span>}
          </footer>
        </section>
      </div>
    </PageLayout>
  );
}

export default Documents;
