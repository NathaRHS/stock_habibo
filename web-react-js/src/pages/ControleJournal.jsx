import { useEffect, useState } from "react";
import { Link, useNavigate, useParams } from "react-router-dom";
import {
  ArrowLeft,
  BadgeCheck,
  Building2,
  CheckCircle2,
  Clock,
  FileDown,
  FileText,
  Package,
  QrCode,
  Search,
  SquarePen,
  Truck,
  TriangleAlert,
  ArrowLeftRight,
} from "lucide-react";
import Button from "../components/Button";
import PdfViewer from "../components/PdfViewer";
import Sidebar from "../components/Sidebar";
import { getAccessToken } from "../services/authService";
import "./css/ControleJournal.css";

const normaliser = (valeur) =>
  String(valeur ?? "")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[_-]+/g, " ")
    .trim()
    .toUpperCase();

const extraireNomFichier = (chemin) =>
  String(chemin ?? "")
    .replaceAll("\\", "/")
    .split("/")
    .filter(Boolean)
    .at(-1);

// Message renvoyé par Spring ({ message }) ou texte brut.
async function lireMessageErreur(response, defaut) {
  const texte = await response.text();
  try {
    const donnees = JSON.parse(texte);
    if (donnees?.message) return donnees.message;
  } catch {
    // Pas du JSON : on garde le texte.
  }
  return texte || `${defaut} (${response.status}).`;
}

function ControleJournal() {
  const { id } = useParams();
  const navigate = useNavigate();
  const springUrl = import.meta.env.VITE_SPRING_URL;
  const token = getAccessToken();
  const [journal, setJournal] = useState(null);
  const [document, setDocument] = useState({
    url: "",
    type: "",
    fichier: null,
  });
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  // « Modifier » sur une entrée : on coche les lots en écart.
  // ecarts = { [detailId]: { coche, attendue } }
  const [modeEcart, setModeEcart] = useState(false);
  const [ecarts, setEcarts] = useState({});

  useEffect(() => {
    const controller = new AbortController();
    let objectUrl = "";
    async function charger() {
      if (!token) {
        setError("Votre session a expiré. Reconnectez-vous.");
        setLoading(false);
        return;
      }
      try {
        const headers = {
          Accept: "application/json",
          Authorization: `Bearer ${token}`,
        };
        const journalResponse = await fetch(
          `${springUrl}/journaux-mouvements/${id}`,
          { headers, signal: controller.signal },
        );
        if (!journalResponse.ok)
          throw new Error(`Session indisponible (${journalResponse.status}).`);
        const journalData = await journalResponse.json();
        setJournal(journalData);
        const nomFichier = extraireNomFichier(journalData.urlPieceJointe);
        if (nomFichier) {
          const response = await fetch(
            `${springUrl}/uploads/${encodeURIComponent(nomFichier)}`,
            {
              headers: { Authorization: `Bearer ${token}` },
              signal: controller.signal,
            },
          );
          if (!response.ok)
            throw new Error(`Pièce jointe indisponible (${response.status}).`);
          const blob = await response.blob();
          objectUrl = URL.createObjectURL(blob);
          setDocument({ url: objectUrl, type: blob.type, fichier: blob });
        }
      } catch (erreur) {
        if (erreur.name !== "AbortError")
          setError(erreur.message || "Chargement impossible.");
      } finally {
        if (!controller.signal.aborted) setLoading(false);
      }
    }
    charger();
    return () => {
      controller.abort();
      if (objectUrl) URL.revokeObjectURL(objectUrl);
    };
  }, [id, springUrl, token]);

  const statutActuel = normaliser(journal?.statut);
  const estEntree = normaliser(journal?.typeMouvementJournal) === "ENTREE";
  // Un inventaire se valide côté auditeur (page Inventaire), pas ici.
  const estInventaire =
    normaliser(journal?.typeMouvementJournal) === "INVENTAIRE";
  const peutDecider = statutActuel === "EN ATTENTE" && !estInventaire;
  // Une entrée avec écart (MODIFIE) reste affectable.
  const peutAffecter =
    statutActuel === "VALIDE" || (estEntree && statutActuel === "MODIFIE");

  function ouvrirModeEcart() {
    // Reprend les écarts déjà signalés, s'il y en a.
    const initial = {};
    (journal?.details ?? []).forEach((d) => {
      if (d.quantiteConditionnementAttendue != null)
        initial[d.id] = {
          coche: true,
          attendue: String(d.quantiteConditionnementAttendue),
        };
    });
    setEcarts(initial);
    setError("");
    setModeEcart(true);
  }

  function annulerModeEcart() {
    setEcarts({});
    setModeEcart(false);
  }

  function basculerLot(detailId) {
    setEcarts((actuels) => ({
      ...actuels,
      [detailId]: {
        coche: !actuels[detailId]?.coche,
        attendue: actuels[detailId]?.attendue ?? "",
      },
    }));
  }

  function changerAttendue(detailId, valeur) {
    setEcarts((actuels) => ({
      ...actuels,
      [detailId]: { ...actuels[detailId], attendue: valeur },
    }));
  }

  async function enregistrerEcarts(lotsCoches) {
    if (!window.confirm(`Signaler ${lotsCoches.length} lot(s) en écart ?`))
      return;
    try {
      setSaving(true);
      setError("");
      const response = await fetch(
        `${springUrl}/journaux-mouvements/${id}/demander-modification`,
        {
          method: "POST",
          headers: {
            Accept: "application/json",
            "Content-Type": "application/json",
            Authorization: `Bearer ${token}`,
          },
          body: JSON.stringify({
            ecarts: lotsCoches.map(({ detail, attendue }) => ({
              detailJournalId: detail.id,
              quantiteConditionnementAttendue: Number(attendue),
            })),
          }),
        },
      );
      if (!response.ok)
        throw new Error(
          await lireMessageErreur(response, "Écart non enregistré"),
        );
      setJournal(await response.json());
      annulerModeEcart();
    } catch (erreur) {
      setError(erreur.message || "Écart non enregistré.");
    } finally {
      setSaving(false);
    }
  }

  async function telechargerBonEcart() {
    try {
      setError("");
      const response = await fetch(
        `${springUrl}/journaux-mouvements/${id}/bon-ecart.pdf`,
        { headers: { Authorization: `Bearer ${token}` } },
      );
      if (!response.ok)
        throw new Error(
          await lireMessageErreur(response, "Bon d'écart indisponible"),
        );
      const url = URL.createObjectURL(await response.blob());
      // « document » est un état de ce composant : on passe par window.
      const lien = window.document.createElement("a");
      lien.href = url;
      lien.download = `bon-ecart-${journal.reference}.pdf`;
      lien.click();
      setTimeout(() => URL.revokeObjectURL(url), 1000);
    } catch (erreur) {
      setError(erreur.message || "Bon d'écart indisponible.");
    }
  }

  async function executerDecision(endpoint, action) {
    if (!window.confirm(`Confirmer : ${action} ?`)) return;
    try {
      setSaving(true);
      setError("");
      const response = await fetch(
        `${springUrl}/journaux-mouvements/${id}/${endpoint}`,
        {
          method: "POST",
          headers: {
            Accept: "application/json",
            Authorization: `Bearer ${token}`,
          },
        },
      );
      if (!response.ok)
        throw new Error(`Décision non enregistrée (${response.status}).`);
      setJournal(await response.json());
    } catch (erreur) {
      setError(erreur.message || "Décision non enregistrée.");
    } finally {
      setSaving(false);
    }
  }

  if (loading)
    return <main className="controle-page">Chargement de la session…</main>;
  if (!journal)
    return (
      <main className="controle-page">
        <Link to="/journaux-mouvements">← Retour aux sessions</Link>
        <p className="controle-error" role="alert">
          {error || "Session indisponible."}
        </p>
      </main>
    );

  const details = Array.isArray(journal.details) ? journal.details : [];
  const nomFichier = extraireNomFichier(journal.urlPieceJointe);
  const totalQuantite = details.reduce(
    (acc, d) => acc + (Number(d.quantite) || 0),
    0,
  );

  // Écarts déjà enregistrés (en conditionnements).
  const lotsEnEcart = details.filter(
    (d) => d.quantiteConditionnementAttendue != null,
  );
  const ecartTotal = lotsEnEcart.reduce(
    (acc, d) =>
      acc +
      Math.abs(
        (Number(d.quantiteConditionnement) || 0) -
          d.quantiteConditionnementAttendue,
      ),
    0,
  );

  // Saisie en cours : lots cochés, tous avec une quantité attendue différente du reçu.
  const lotsCoches = details
    .filter((d) => ecarts[d.id]?.coche)
    .map((d) => ({ detail: d, attendue: ecarts[d.id].attendue }));
  const saisieValide =
    lotsCoches.length > 0 &&
    lotsCoches.every(
      ({ detail, attendue }) =>
        attendue !== "" &&
        Number.isInteger(Number(attendue)) &&
        Number(attendue) >= 0 &&
        Number(attendue) !== Number(detail.quantiteConditionnement),
    );

  return (
    <div className="controle-shell">
      <Sidebar />
      <section className="controle-main-section">
        <header className="controle-global-topbar">
          <p>Opérations / Contrôle du journal</p>
          <label>
            <Search size={16} />
            <input placeholder="Rechercher" type="search" />
          </label>
          <div className="controle-global-user">
            <span>AR</span>
            <div>
              <strong>Administrateur</strong>
              <small>Responsable entrepôt</small>
            </div>
          </div>
        </header>
        <main className="controle-app">
          {/* Topbar aux standards du design UI/UX */}
          <header className="topbar">
            <div className="topbar-left">
              <Link
                className="controle-back"
                to="/journaux-mouvements"
                style={{
                  textDecoration: "none",
                  color: "inherit",
                  display: "flex",
                  alignItems: "center",
                  marginRight: "8px",
                }}
              >
                <ArrowLeft size={18} />
              </Link>
              <div className="title-group">
                <h1>
                  {journal.reference}
                  <span className="badge-status">
                    <Clock size={13} />
                    {journal.statut}
                  </span>
                </h1>
                <div className="meta-info">
                  {journal.fournisseur || "Fournisseur Test"} · Réception
                  d'entrepôt
                </div>
              </div>
            </div>

            {/* Actions : en haut, bien visibles */}
            <div className="topbar-right">
              {peutDecider && !modeEcart && (
                <>
                  <Button
                    variant="secondary"
                    className="btn btn-outline"
                    disabled={saving}
                    onClick={() =>
                      estEntree
                        ? ouvrirModeEcart()
                        : executerDecision(
                            "demander-modification",
                            "Demander une modification",
                          )
                    }
                    type="button"
                    icon={<SquarePen size={16} />}
                  >
                    {estEntree ? "Marquer un écart" : "Modifier"}
                  </Button>
                  <Button
                    className="btn btn-accent"
                    disabled={saving}
                    onClick={() =>
                      executerDecision("valider", "Valider la réception")
                    }
                    type="button"
                    icon={<CheckCircle2 size={16} />}
                  >
                    {saving ? "Enregistrement…" : "Valider la réception"}
                  </Button>
                </>
              )}
              {modeEcart && (
                <>
                  <Button
                    variant="secondary"
                    className="btn btn-outline"
                    disabled={saving}
                    onClick={annulerModeEcart}
                    type="button"
                  >
                    Annuler
                  </Button>
                  <Button
                    className="btn btn-accent"
                    disabled={saving || !saisieValide}
                    onClick={() => enregistrerEcarts(lotsCoches)}
                    type="button"
                  >
                    {saving
                      ? "Enregistrement…"
                      : `Enregistrer l'écart${lotsCoches.length ? ` (${lotsCoches.length})` : ""}`}
                  </Button>
                </>
              )}
              {estEntree && lotsEnEcart.length > 0 && !modeEcart && (
                <Button
                  variant="secondary"
                  className="btn btn-outline"
                  onClick={telechargerBonEcart}
                  type="button"
                  icon={<FileDown size={16} />}
                >
                  Bon d'écart
                </Button>
              )}
              {peutAffecter && !modeEcart && (
                <Button
                  className="btn btn-accent"
                  onClick={() =>
                    journal.typeMouvementJournal === "INVENTAIRE"
                      ? navigate(`/inventaire/${id}`)
                      : navigate(
                          `/journaux-mouvements/${id}/affectation-stock`,
                        )
                  }
                  type="button"
                >
                  {journal.typeMouvementJournal === "INVENTAIRE"
                    ? "consulter les détails de l'inventaire"
                    : "Affecter les emplacements"}
                </Button>
              )}
            </div>
          </header>

          {/* Metrics Strip inspiré du design B2B moderne */}
          <section className="metrics-grid">
            <div className="metric-item">
              <span className="metric-label">
                <ArrowLeftRight size={16} />
                Type de flux
              </span>
              <span className="metric-value">
                {journal.typeMouvementJournal || "Entrée de stock"}
              </span>
            </div>
            <div className="metric-item">
              <span className="metric-label">
                <Truck size={16} />
                Fournisseur
              </span>
              <span className="metric-value">
                {journal.fournisseur || "Non renseigné"}
              </span>
            </div>
            <div className="metric-item">
              <span className="metric-label">
                <Building2 size={16} />
                Client
              </span>
              <span className="metric-value">
                {journal.nomClient || "Non renseigné"}
              </span>
            </div>
            <div className="metric-item">
              <span className="metric-label">
                <QrCode size={16} />
                Lignes scannées
              </span>
              <span className="metric-value">
                {details.length} / {details.length} lignes
              </span>
            </div>
          </section>

          {error && (
            <p
              className="controle-error"
              role="alert"
              style={{
                margin: "16px 36px",
                padding: "12px",
                background: "#fef2f2",
                color: "#991b1b",
                borderRadius: "6px",
              }}
            >
              {error}
            </p>
          )}

          {/* Workspace en deux colonnes (Document & Résultats) */}
          <div className="controle-workspace">
            {/* Left: Document Viewer */}
            <section className="viewer-pane">
              <div className="pane-header">
                <span>
                  <FileText size={16} style={{ verticalAlign: "-3px", marginRight: "6px" }} />
                  Document d'origine
                </span>
                <span
                  style={{
                    fontFamily: "monospace",
                    fontSize: "11px",
                    fontWeight: "500",
                    textTransform: "none",
                    color: "var(--text)",
                  }}
                >
                  {nomFichier || "aucun-document"}
                </span>
              </div>
              <div className="doc-container">
                {!nomFichier || !document.url ? (
                  <Empty>
                    {nomFichier
                      ? "Aperçu indisponible."
                      : "Aucune pièce jointe."}
                  </Empty>
                ) : document.type.startsWith("image/") ? (
                  <div
                    className="paper-sheet"
                    style={{
                      padding: "20px",
                      display: "flex",
                      justifyContent: "center",
                    }}
                  >
                    <img
                      className="controle-image"
                      src={document.url}
                      alt={`Pièce jointe ${nomFichier}`}
                      style={{
                        maxWidth: "100%",
                        maxHeight: "450px",
                        objectFit: "contain",
                        borderRadius: "8px",
                      }}
                    />
                  </div>
                ) : document.type === "application/pdf" ? (
                  <PdfViewer
                    fichier={document.fichier}
                    urlTelechargement={document.url}
                    nomFichier={nomFichier}
                  />
                ) : (
                  <Empty>
                    <a href={document.url} download={nomFichier}>
                      Télécharger le fichier
                    </a>
                  </Empty>
                )}
              </div>
            </section>

            {/* Right: Scanned Result */}
            <aside className="results-pane">
              <div className="pane-header">
                <span>
                  <Package size={16} style={{ verticalAlign: "-3px", marginRight: "6px" }} />
                  Résultat du terrain
                </span>
                <span
                  style={{
                    fontWeight: "700",
                    color: "var(--text)",
                    fontFamily: "monospace",
                    textTransform: "none",
                  }}
                >
                  {totalQuantite} unités totales
                </span>
              </div>

              <div className="results-content">
                <div>
                  <div className="section-title">
                    <span>Articles scannés</span>
                    <span
                      style={{
                        fontSize: "11px",
                        color: "var(--muted)",
                        fontWeight: "500",
                      }}
                    >
                      {details.length} produit{details.length > 1 ? "s" : ""}
                    </span>
                  </div>

                  {modeEcart && (
                    <p className="ecart-consigne">
                      Cochez les lots en écart et saisissez la quantité prévue
                      sur le bon fournisseur (en conditionnements).
                    </p>
                  )}

                  {!details.length ? (
                    <Empty>Aucun produit enregistré pour cette session.</Empty>
                  ) : (
                    <div className="scanned-list">
                      {details.map((d) => {
                        const saisie = ecarts[d.id];
                        const ecartEnregistre =
                          d.quantiteConditionnementAttendue != null;
                        return (
                          <div
                            className={`scanned-item${saisie?.coche ? " scanned-item-ecart" : ""}`}
                            key={d.id}
                          >
                            <div className="item-info">
                              {modeEcart ? (
                                <label className="item-check">
                                  <input
                                    type="checkbox"
                                    checked={!!saisie?.coche}
                                    onChange={() => basculerLot(d.id)}
                                  />
                                  <h4>{d.nomArticle}</h4>
                                </label>
                              ) : (
                                <h4>{d.nomArticle}</h4>
                              )}
                              {ecartEnregistre && !modeEcart ? (
                                <span className="item-ecart">
                                  <TriangleAlert size={14} />
                                  Écart : attendu{" "}
                                  {d.quantiteConditionnementAttendue} · reçu{" "}
                                  {d.quantiteConditionnement}
                                </span>
                              ) : (
                                <span>
                                  <BadgeCheck size={16} />
                                  Code scanné validé
                                </span>
                              )}
                            </div>
                            {modeEcart && saisie?.coche ? (
                              <label className="item-attendu">
                                <span>Attendu</span>
                                <input
                                  type="number"
                                  min="0"
                                  step="1"
                                  value={saisie.attendue}
                                  placeholder={String(
                                    d.quantiteConditionnement ?? "",
                                  )}
                                  onChange={(event) =>
                                    changerAttendue(d.id, event.target.value)
                                  }
                                />
                                <small>reçu {d.quantiteConditionnement}</small>
                              </label>
                            ) : (
                              <div className="item-qty">
                                {" "}
                                {d.quantiteConditionnement}
                                <span style={{ fontSize: "10px" }}>
                                  conditionnements
                                </span>{" "}
                              </div>
                            )}
                          </div>
                        );
                      })}
                    </div>
                  )}
                </div>

                {/* Summary Block */}
                <div className="control-summary">
                  <div className="summary-row">
                    <span>Lignes contrôlées</span>
                    <strong>
                      {details.length} / {details.length}
                    </strong>
                  </div>
                  <div className="summary-row">
                    <span>État général</span>
                    <span
                      className={
                        statutActuel === "VALIDE" ? "text-success" : ""
                      }
                    >
                      {journal.statut}
                    </span>
                  </div>
                  <div className="summary-row">
                    <span>Écart constaté</span>
                    <strong>
                      {lotsEnEcart.length
                        ? `${ecartTotal} conditionnement${ecartTotal > 1 ? "s" : ""} · ${lotsEnEcart.length} lot${lotsEnEcart.length > 1 ? "s" : ""}`
                        : "Aucun"}
                    </strong>
                  </div>
                </div>
              </div>

            </aside>
          </div>
        </main>
      </section>
    </div>
  );
}

function Info({ label, value }) {
  return (
    <div className="metric-item">
      <span className="metric-label">{label}</span>
      <span className="metric-value">{value}</span>
    </div>
  );
}

function PanelTitle({ kicker, title, children }) {
  return (
    <header className="controle-panel-title">
      <div>
        <span className="controle-kicker">{kicker}</span>
        <h2>{title}</h2>
      </div>
      {children}
    </header>
  );
}

function Empty({ children }) {
  return (
    <div
      className="controle-empty"
      style={{ padding: "24px", textAlign: "center", color: "#6b7280" }}
    >
      {children}
    </div>
  );
}

export default ControleJournal;
