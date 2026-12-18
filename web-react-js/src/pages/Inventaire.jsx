import { useEffect, useRef, useState } from "react";
import { useParams } from "react-router-dom";
import { ArrowLeft, Scale, Search } from "lucide-react";
import Sidebar from "../components/Sidebar";
import LienUser from "../components/LienUser";
import Modal from "../components/Modal";
import { getAuthenticatedUser } from "../services/authService";
import { useNavigate } from "react-router-dom";
import {
  changerStatutInventaire,
  chargerDonneesControleInventaire,
  reajusterStockInventaire,
} from "../services/inventaireService";
import "./css/Inventaire.css";
import { enColis } from "../utils/quantite";

// Clé d'un lot dans un emplacement : la même que côté serveur.
const cleLot = (ligne) =>
  `${ligne.emplacementId}|${ligne.articleId}|${ligne.dlc}|${ligne.dlv}`;

const LIBELLES_RESULTAT = {
  AJUSTE: "Ajusté",
  PARTIEL: "En partie",
  IGNORE: "Non ajusté",
};

// "2027-03-12" devient "12/03/2027".
function formaterJour(iso) {
  if (!iso) return "—";
  const [annee, mois, jour] = iso.split("-");
  return `${jour}/${mois}/${annee}`;
}

function Inventaire() {
  const { id } = useParams();
  const springUrl = import.meta.env.VITE_SPRING_URL;
  const [inventaire, setInventaire] = useState(null);
  const [racks, setRacks] = useState([]);
  const [emplacements, setEmplacements] = useState([]);
  const [rackSelectionne, setRackSelectionne] = useState(null);
  const [ligneSelectionnee, setLigneSelectionnee] = useState(null);
  const [recherche, setRecherche] = useState("");
  const [filtre, setFiltre] = useState("TOUS");
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  // Réajustement du stock : fenêtre, lots cochés, envoi et bilan.
  const [ajustementOuvert, setAjustementOuvert] = useState(false);
  const [lotsCoches, setLotsCoches] = useState(new Set());
  const [ajustementEnCours, setAjustementEnCours] = useState(false);
  const [bilanAjustement, setBilanAjustement] = useState(null);
  // L'administrateur crée l'inventaire ; la vérification, la validation et le
  // réajustement reviennent à l'auditeur.
  const estAuditeur = getAuthenticatedUser()?.role === "AUDITEUR";

  const ecartsRef = useRef(null);
  const defilementInitialEffectue = useRef(false);

  useEffect(() => {
    if (!loading && inventaire && !defilementInitialEffectue.current) {
      defilementInitialEffectue.current = true;

      requestAnimationFrame(() => {
        ecartsRef.current?.scrollIntoView({
          block: "start",
          behavior: "instant",
        });
      });
    }
  }, [loading, inventaire]);

  useEffect(() => {
    async function charger() {
      try {
        const {
          inventaire: dataInventaire,
          racks: dataRacks,
          emplacements: dataEmplacements,
        } = await chargerDonneesControleInventaire(springUrl, id);
        const lignes = (dataInventaire.details || []).map((ligne) => ({
          emplacementId: ligne.emplacementId ?? ligne.EmplacementId,
          nomEmplacement: ligne.nomEmplacement,
          nomRack: ligne.nomRack,
          numeroEtage: ligne.numeroEtage,
          articleId: ligne.articleId ?? ligne.ArticleId,
          nomArticle: ligne.nomArticle,
          quantiteTheorique: ligne.quantiteTheorique ?? 0,
          quantiteComptee:
            ligne.quantiteComptee ?? ligne.quanantiteComptee ?? 0,
          ecart: ligne.ecart ?? 0,
          nomConditionnement: ligne.nomConditionnement ?? null,
          piecesParConditionnement: ligne.piecesParConditionnement ?? null,
          user: ligne.user ?? "",
          userId: ligne.userId ?? "",
          imageUser: ligne.imageUser ?? null,
          // Lot compté (vide pour les comptages anciens, faits par article).
          dlc: ligne.dlc ?? null,
          dlv: ligne.dlv ?? null,
          // Lot attendu dans un emplacement compté, mais jamais scanné.
          nonCompte: Boolean(ligne.nonCompte),
        }));
        setInventaire({ ...dataInventaire, details: lignes });
        setRacks(dataRacks);
        setEmplacements(dataEmplacements);
        setRackSelectionne(dataRacks[0] || null);
        setLigneSelectionnee(lignes[0] || null);
      } catch (erreur) {
        setError(erreur.message);
      } finally {
        setLoading(false);
      }
    }
    charger();
  }, [id, springUrl]);

  const lignes = inventaire?.details || [];

  lignes.map((l) => {
    console.log("USER , " + l.user);
  });
  const lignesAvecEcart = lignes.filter((ligne) => ligne.ecart !== 0);
  const emplacementsDuRack = emplacements.filter(
    (emplacement) => emplacement.rackId === rackSelectionne?.id,
  );
  const lignesAffichees = lignesAvecEcart.filter((ligne) => {
    const texte = recherche.toLowerCase();
    const rechercheOk =
      ligne.nomArticle?.toLowerCase().includes(texte) ||
      ligne.nomEmplacement?.toLowerCase().includes(texte) ||
      ligne.nomRack?.toLowerCase().includes(texte);
    const filtreOk =
      filtre === "TOUS" ||
      (filtre === "MANQUE" && ligne.ecart < 0) ||
      (filtre === "SURPLUS" && ligne.ecart > 0);
    return rechercheOk && filtreOk;
  });

  // Un emplacement peut contenir plusieurs lots : on montre d'abord celui en écart.
  function trouverLigne(emplacementId) {
    const duSlot = lignes.filter((ligne) => ligne.emplacementId === emplacementId);
    return duSlot.find((ligne) => ligne.ecart !== 0) || duSlot[0];
  }

  const nombreEmplacementsComptes = new Set(
    lignes.map((ligne) => ligne.emplacementId),
  ).size;

  function classeEmplacement(ligne) {
    if (!ligne) return "slot-pending";
    if (ligne.ecart < 0) return "slot-missing";
    if (ligne.ecart > 0) return "slot-surplus";
    return "slot-ok";
  }

  function texteEmplacement(ligne) {
    if (!ligne) return "Non compté";
    if (ligne.ecart === 0) return "Conforme";
    return `${ligne.ecart > 0 ? "+" : ""}${enColis(ligne.ecart, ligne)}`;
  }

  function selectionnerEmplacement(emplacement) {
    const ligne = trouverLigne(emplacement.id);
    setLigneSelectionnee(
      ligne || {
        emplacementId: emplacement.id,
        nomEmplacement: emplacement.nomEmplacement,
        nomRack: emplacement.nomRack,
        numeroEtage: emplacement.numeroEtage,
        nomArticle: "Aucun comptage enregistré",
        quantiteTheorique: null,
        quantiteComptee: null,
        ecart: null,
      },
    );
  }

  function texteLot(ligne) {
    return `DLC ${formaterJour(ligne.dlc)} · DLV ${formaterJour(ligne.dlv)}`;
  }

  function resultatLigne(ligne) {
    if (!ligne || ligne.ecart === null) return "Non compté";
    if (ligne.ecart < 0) return "Manque détecté";
    if (ligne.ecart > 0) return "Surplus détecté";
    return "Conforme";
  }

  async function changerStatut(action) {
    try {
      setError("");
      const journal = await changerStatutInventaire(springUrl, id, action);
      setInventaire({ ...inventaire, statut: journal.statut });
    } catch (erreur) {
      setError(erreur.message);
    }
  }

  // Seuls les lots connus (avec DLC et DLV) peuvent être réajustés.
  const lotsAjustables = lignes.filter(
    (ligne) => ligne.ecart !== 0 && ligne.dlc && ligne.dlv,
  );

  function ouvrirAjustement() {
    setLotsCoches(new Set(lotsAjustables.map(cleLot)));
    setBilanAjustement(null);
    setError("");
    setAjustementOuvert(true);
  }

  function basculerLot(cle) {
    setLotsCoches((actuels) => {
      const suivants = new Set(actuels);
      if (suivants.has(cle)) suivants.delete(cle);
      else suivants.add(cle);
      return suivants;
    });
  }

  async function confirmerAjustement() {
    setAjustementEnCours(true);
    setError("");
    try {
      const choisis = lotsAjustables
        .filter((ligne) => lotsCoches.has(cleLot(ligne)))
        .map(({ emplacementId, articleId, dlc, dlv }) => ({
          emplacementId,
          articleId,
          dlc,
          dlv,
        }));
      const bilan = await reajusterStockInventaire(springUrl, id, choisis);
      setBilanAjustement(bilan);
      setInventaire({ ...inventaire, statut: "CLOTURE" });
    } catch (erreur) {
      setError(erreur.message);
      setAjustementOuvert(false);
    } finally {
      setAjustementEnCours(false);
    }
  }

  const navigate = useNavigate();

  if (loading) return <div className="inventory-message">Chargement…</div>;
  if (!inventaire) return <div className="inventory-message">{error}</div>;

  return (
    <div className="inventory-page">
      <Sidebar />

      <section className="inventory-main">
        <header className="inventory-topbar">
          <p>Inventaires / {inventaire.reference}</p>
          <label>
            <Search size={16} />
            <input
              value={recherche}
              onChange={(e) => setRecherche(e.target.value)}
              placeholder="Article, rack ou emplacement"
            />
          </label>
          <div className="inventory-user">
            <span>AR</span>
            <div>
              <strong>Administrateur</strong>
              <small>Responsable entrepôt</small>
            </div>
          </div>
        </header>

        <main className="inventory-content">
          <header className="inventory-heading">
            <div>
              {inventaire.statut === "EN COURS" ? (
                <h2 className="comptage-en-cours">Comptage en cours....</h2>
              ) : (
                ""
              )}

              <h1>Contrôle visuel de l’inventaire</h1>
              <p>
                Localisez les écarts et examinez les comptages avant validation.
              </p>
            </div>
            <div className="inventory-actions">
              <button
                className="bouton-lien"
                onClick={() => navigate("/inventaires")}
                type="button"
              >
                <ArrowLeft size={16} />
                Retour
              </button>
              {estAuditeur &&
                inventaire.statut !== "VALIDE" &&
                inventaire.statut !== "CLOTURE" && (
                  <button onClick={() => changerStatut("valider")}>
                    Valider l’inventaire
                  </button>
                )}
              {estAuditeur && inventaire.statut === "VALIDE" && (
                <button onClick={ouvrirAjustement}>
                  <Scale size={16} />
                  Réajuster le stock
                </button>
              )}
              {inventaire.statut === "CLOTURE" && (
                <span className="inventory-cloture">Stock réajusté</span>
              )}
            </div>
          </header>
          {error && <div className="inventory-error">{error}</div>}

          <section className="inventory-summary">
            <div>
              <span>Journal</span>
              <strong>{inventaire.reference}</strong>
            </div>
            <div>
              <span>État</span>
              <strong>{inventaire.statut}</strong>
            </div>
            <div>
              <span>Participants</span>
              <strong>{inventaire.nombreParticipants}</strong>
            </div>
            <div>
              <span>Emplacements comptés</span>
              <strong>
                {nombreEmplacementsComptes} / {emplacements.length}
              </strong>
            </div>
            <div>
              <span>Écarts détectés</span>
              <strong className="danger-number">
                {lignesAvecEcart.length}
              </strong>
            </div>
          </section>

          <div className="inventory-control">
            <section className="inventory-panel">
              <header className="inventory-panel-head">
                <div className="left-cc">
                  <h2>Cartographie du comptage</h2>
                  <p>
                    Sélectionnez un emplacement pour consulter son résultat.
                  </p>
                </div>
                <div className="rack-tabs">
                  {racks.map((rack) => (
                    <button
                      className={
                        rackSelectionne?.id === rack.id ? "active" : ""
                      }
                      key={rack.id}
                      onClick={() => setRackSelectionne(rack)}
                    >
                      {rack.name}
                    </button>
                  ))}
                </div>
              </header>
              <div className="inventory-legend">
                <span>
                  <i className="ok" />
                  Conforme
                </span>
                <span>
                  <i className="missing" />
                  Manque
                </span>
                <span>
                  <i className="surplus" />
                  Surplus
                </span>
                <span>
                  <i />
                  Non compté
                </span>
              </div>
              <div className="rack-heading">
                <strong>{rackSelectionne?.name}</strong>
                <span>
                  {rackSelectionne?.nombreEtages || 0} étages ·{" "}
                  {emplacementsDuRack.length} emplacements
                </span>
              </div>
              <div className="rack-map">
                {[5, 4, 3, 2, 1].map((etage) => (
                  <div className="rack-level" key={etage}>
                    <span>Étage {etage}</span>
                    {emplacementsDuRack
                      .filter((emp) => emp.numeroEtage === etage)
                      .sort((a, b) =>
                        a.nomEmplacement.localeCompare(b.nomEmplacement),
                      )
                      .map((emp) => {
                        const ligne = trouverLigne(emp.id);
                        return (
                          <button
                            className={`inventory-slot ${classeEmplacement(ligne)} ${ligneSelectionnee?.emplacementId === emp.id ? "selected" : ""}`}
                            key={emp.id}
                            onClick={() => selectionnerEmplacement(emp)}
                          >
                            <strong>{emp.nomEmplacement}</strong>
                            <span>{texteEmplacement(ligne)}</span>
                            <i />
                          </button>
                        );
                      })}
                  </div>
                ))}
                <div className="rack-aisle">
                  Allée de circulation · vue frontale
                </div>
              </div>
            </section>

            <aside className="inventory-panel inventory-detail">
              <header className="inventory-panel-head">
                <div>
                  <h2>Détail de l’emplacement</h2>
                  <p>Résultat du comptage sélectionné</p>
                </div>
              </header>
              {ligneSelectionnee ? (
                <>
                  <div className="selected-location">
                    <div>
                      <strong>{ligneSelectionnee.nomEmplacement}</strong>
                      <small>
                        {ligneSelectionnee.nomRack} · Étage{" "}
                        {ligneSelectionnee.numeroEtage}
                      </small>
                    </div>
                    <span>{resultatLigne(ligneSelectionnee)}</span>
                  </div>
                  <div className="selected-article">
                    <span>Article compté</span>
                    <strong>{ligneSelectionnee.nomArticle}</strong>
                    {ligneSelectionnee.dlc && (
                      <small>{texteLot(ligneSelectionnee)}</small>
                    )}
                  </div>
                  <div className="inventory-comparison">
                    <div>
                      <span>Théorique</span>
                      <strong>
                        {enColis(ligneSelectionnee.quantiteTheorique, ligneSelectionnee)}
                      </strong>
                    </div>
                    <div>
                      <span>Comptée</span>
                      <strong>
                        {enColis(ligneSelectionnee.quantiteComptee, ligneSelectionnee)}
                      </strong>
                    </div>
                    <div>
                      <span>Écart</span>
                      <strong>
                        {ligneSelectionnee.ecart > 0 ? "+" : ""}
                        {enColis(ligneSelectionnee.ecart, ligneSelectionnee)}
                      </strong>
                    </div>
                  </div>
                  <p className="inventory-note">
                    {ligneSelectionnee.ecart === null
                      ? "Cet emplacement n’a pas encore été compté."
                      : ligneSelectionnee.ecart === 0
                        ? "Le comptage correspond au stock informatique."
                        : "Le stock physique diffère du stock informatique. Une décision est nécessaire."}
                  </p>
                </>
              ) : (
                <p className="inventory-note">Sélectionnez un emplacement.</p>
              )}
              <button
                className={ligneSelectionnee ? "redaction redaction-active" : "redaction"}
                disabled={inventaire.statut === "EN COURS"}
                onClick={() =>
                  navigate(`/recapitulatif/${inventaire?.journalId}`)
                }
              >
                Rediger le rapport{" "}
              </button>
            </aside>
          </div>

          <section ref={ecartsRef} className="inventory-panel inventory-issues">
            <header className="inventory-panel-head">
              <div>
                <h2>Écarts nécessitant une décision</h2>
                <p>Comparaison entre le stock informatique et le comptage.</p>
              </div>
              <select
                value={filtre}
                onChange={(e) => setFiltre(e.target.value)}
              >
                <option value="TOUS">Tous les écarts</option>
                <option value="MANQUE">Manques</option>
                <option value="SURPLUS">Surplus</option>
              </select>
            </header>
            <table>
              <thead>
                <tr>
                  <th>Emplacement</th>
                  <th>Article</th>
                  <th>Rack / étage</th>
                  <th>Théorique</th>
                  <th>Comptée</th>
                  <th>Écart</th>
                  <th>Utilisateurs responsable </th>
                  <th>Action</th>
                </tr>
              </thead>
              <tbody>
                {lignesAffichees.map((ligne) => (
                  <tr
                    key={`${ligne.emplacementId}-${ligne.articleId}-${ligne.dlc}-${ligne.dlv}`}
                  >
                    <td>
                      <strong>{ligne.nomEmplacement}</strong>
                    </td>
                    <td>
                      {ligne.nomArticle}
                      {ligne.dlc && (
                        <small className="inventory-lot">{texteLot(ligne)}</small>
                      )}
                    </td>
                    <td>
                      {ligne.nomRack} · Étage {ligne.numeroEtage}
                    </td>
                    <td>{enColis(ligne.quantiteTheorique, ligne)}</td>
                    <td>{ligne.nonCompte ? "Non compté" : enColis(ligne.quantiteComptee, ligne)}</td>
                    <td className={ligne.ecart < 0 ? "negative" : "positive"}>
                      {ligne.ecart > 0 ? "+" : ""}
                      {enColis(ligne.ecart, ligne)}
                    </td>
                    <td>
                      <LienUser
                        avecPhoto
                        nom={ligne.user}
                        photoUrl={ligne.imageUser}
                        userId={ligne.userId}
                      />
                    </td>
                    <td>
                      <button
                        className="examiner-button"
                        onClick={() => {
                          setRackSelectionne(
                            racks.find((rack) => rack.name === ligne.nomRack),
                          );
                          setLigneSelectionnee(ligne);
                          window.scrollTo({ top: 160, behavior: "smooth" });
                        }}
                      >
                        Examiner
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
            {lignesAffichees.length === 0 && (
              <div className="no-issues">
                Aucun écart ne correspond à ce filtre.
              </div>
            )}
            {inventaire.statut !== "VALIDE" && (
              <footer className="review-footer">
                <div>
                  <strong>Le comptage doit être repris ?</strong>
                  <small>Le journal passera à l’état MODIFIE.</small>
                </div>
                {/* <button onClick={() => changerStatut("demander-modification")}>
                    Demander une modification
                  </button> */}
              </footer>
            )}
          </section>
        </main>
      </section>

      <Modal
        ouverte={ajustementOuvert}
        titre={bilanAjustement ? "Stock réajusté" : "Réajuster le stock"}
        fermetureAutorisee={!ajustementEnCours}
        onClose={() => setAjustementOuvert(false)}
        actions={
          bilanAjustement ? (
            <button
              type="button"
              className="ajustement-principal"
              onClick={() => setAjustementOuvert(false)}
            >
              Fermer
            </button>
          ) : (
            <>
              <button
                type="button"
                className="ajustement-secondaire"
                disabled={ajustementEnCours}
                onClick={() => setAjustementOuvert(false)}
              >
                Annuler
              </button>
              <button
                type="button"
                className="ajustement-principal"
                disabled={ajustementEnCours}
                onClick={confirmerAjustement}
              >
                {ajustementEnCours
                  ? "Réajustement…"
                  : `Réajuster ${lotsCoches.size} lot(s)`}
              </button>
            </>
          )
        }
      >
        {bilanAjustement ? (
          <div className="ajustement">
            <p className="ajustement-consigne">
              {bilanAjustement.mouvementsCrees} mouvement(s) créé(s).
              L’inventaire est clôturé.
            </p>
            <ul className="ajustement-liste">
              {bilanAjustement.lots.map((lot) => (
                <li key={cleLot(lot)}>
                  <div>
                    <strong>
                      {lot.nomEmplacement} · {lot.nomArticle}
                    </strong>
                    <small>
                      {lot.dlc ? texteLot(lot) : "Sans lot"}
                      {lot.raison ? ` — ${lot.raison}` : ""}
                    </small>
                  </div>
                  <span className={`ajustement-resultat ajustement-${lot.resultat}`}>
                    {LIBELLES_RESULTAT[lot.resultat] ?? lot.resultat}
                  </span>
                </li>
              ))}
            </ul>
          </div>
        ) : (
          <div className="ajustement">
            <p className="ajustement-consigne">
              Chaque lot coché reçoit un mouvement d’ajustement de la taille de
              son écart. L’inventaire sera ensuite clôturé : on ne pourra plus
              le réajuster.
            </p>
            {lotsAjustables.length === 0 ? (
              <p className="ajustement-consigne">
                Aucun écart sur un lot connu : l’inventaire sera seulement
                clôturé.
              </p>
            ) : (
              <ul className="ajustement-liste">
                {lotsAjustables.map((ligne) => {
                  const cle = cleLot(ligne);
                  return (
                    <li key={cle}>
                      <label>
                        <input
                          type="checkbox"
                          checked={lotsCoches.has(cle)}
                          onChange={() => basculerLot(cle)}
                        />
                        <div>
                          <strong>
                            {ligne.nomEmplacement} · {ligne.nomArticle}
                          </strong>
                          <small>
                            {texteLot(ligne)}
                            {ligne.nonCompte ? " — non compté" : ""}
                          </small>
                        </div>
                      </label>
                      <span
                        className={ligne.ecart < 0 ? "negative" : "positive"}
                      >
                        {ligne.ecart > 0 ? "+" : ""}
                        {enColis(ligne.ecart, ligne)}
                      </span>
                    </li>
                  );
                })}
              </ul>
            )}
          </div>
        )}
      </Modal>
    </div>
  );
}

export default Inventaire;
