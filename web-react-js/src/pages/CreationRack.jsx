import { useState } from "react";
import { useNavigate, useParams } from "react-router-dom";
import { creerRackComplet } from "../services/entrepotService";
import "./css/CreateRack.css";
import Sidebar from "../components/Sidebar";

function CreationRack() {
  const { lastRack } = useParams();
  const [niveaux, setNiveaux] = useState(1);
  const [parNiveau, setParNiveau] = useState(1);
  const prochainNom = lettrePlusUn(lastRack.slice(-1));
  const total = niveaux * parNiveau;
  const springUrl = import.meta.env.VITE_SPRING_URL;
  const navigate = useNavigate();
  const [enCours, setEnCours] = useState(false);
  const [erreur, setErreur] = useState("");

  function lettrePlusUn(lettre) {
    return String.fromCharCode(lettre.charCodeAt(0) + 1);
  }

  // Même règle que l'aperçu : D001, D002... réparties par niveau.
  function construireEmplacements() {
    return Array.from({ length: total }, (_, i) => ({
      nomEmplacement: `${prochainNom}${String(i + 1).padStart(3, "0")}`,
      numeroEtage: Math.floor(i / parNiveau) + 1,
    }));
  }

  async function creer(e) {
    e.preventDefault();
    setEnCours(true);
    setErreur("");
    try {
      await creerRackComplet(springUrl, {
        name: `RACK ${prochainNom}`,
        nombreEtages: niveaux,
        emplacements: construireEmplacements(),
      });
      navigate("/rack");
    } catch (err) {
      setErreur(err.message || "Création impossible.");
    } finally {
      setEnCours(false);
    }
  }

  return (
    <div className="creation-shell">
      <Sidebar />
      <main className="creation-page">
        <h1>Nouveau rack : {prochainNom}</h1>

        <div className="creation-carte">
          <form className="creation-formulaire" onSubmit={creer}>
            <label>
              Nombre de niveaux
              <input
                type="number"
                min="1"
                max="20"
                value={niveaux}
                onChange={(e) => setNiveaux(Number(e.target.value))}
              />
            </label>
            <label>
              Emplacements par niveau
              <input
                type="number"
                min="1"
                max="30"
                value={parNiveau}
                onChange={(e) => setParNiveau(Number(e.target.value))}
              />
            </label>
            <button type="submit" disabled={enCours}>
              {enCours ? "Création…" : "Créer le rack"}
            </button>
          </form>
          {erreur && (
            <p className="creation-erreur" role="alert">
              {erreur}
            </p>
          )}
        </div>

        <div className="creation-carte">
          <h2>Aperçu : {total} emplacement(s)</h2>
          <div className="listes" style={{ "--colonnes": parNiveau }}>
            {Array.from({ length: total }, (_, i) => (
              <div className="case" key={i}>
                {prochainNom}
                {String(i + 1).padStart(3, "0")}
              </div>
            ))}
          </div>
        </div>
      </main>
    </div>
  );
}
export default CreationRack;
