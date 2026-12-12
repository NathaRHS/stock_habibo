import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { BrowserRouter, Route, Routes } from "react-router-dom";
import "./index.css";
import Accueil from "./pages/Accueil";
import Login from "./pages/Login";
import ListeUtilisateur from "./pages/ListeUtilisateur";
import ListeTypeConditionnement from "./pages/ListeTypeConditionnement";
import ListeTypeMouvementJournal from "./pages/ListeTypeMouvementJournal";
import ControleJournal from "./pages/ControleJournal";
import CreateUtilisateur from "./pages/creations/CreateUtilisateur";
import CreatePaletteConditionnement from "./pages/creations/CreatePaletteConditionnement";
import RecapitulatifEntreeStock from "./pages/RecapitulatifEntreeStock";
import Inventaire from "./pages/Inventaire";
import ListeInventaire from "./pages/ListeInventaire";
import Recapitulatif from "./pages/Recapitulatif";
import CreateCommande from "./pages/creations/CreateCommande";
import AffectationSortie from "./pages/AffectationSortie";
// Nouvelles versions en cours de validation (src/new-pages)
import NewListeJournal from "./new-pages/ListeJournal/ListeJournal";
import NewAffectationStock from "./new-pages/AffectationStock/AffectationStock";
import NewActivites from "./new-pages/Activites/Activites";
import NewListeArticle2 from "./new-pages/ListeArticle/ListeArticle";
import NewListeConditionnement2 from "./new-pages/ListeConditionnement/ListeConditionnement";
import NewReferentiels from "./new-pages/Referentiels/Referentiels";
import RackView from "./pages/Rackview";
import AvecPanneauActivite from "./components/AvecPanneauActivite";
import RouteProtegee from "./components/RouteProtegee";
import CreationRack from "./pages/CreationRack";
import Referentiels from "./pages/Referentiels";
import ParametrageSuggestion from "./pages/ParametrageSuggestion";
import Documents from "./pages/Documents";
import GenererBon from "./pages/GenererBon";
import Profil from "./new-pages/Profil/Profil"
import ReinitialisationMotDePasse from "./pages/ReinitialisationMotDePasse";
import ListeConditionnement2 from "./new-pages/ListeConditionnement/ListeConditionnement";

createRoot(document.getElementById("root")).render(
  <StrictMode>
    <BrowserRouter>
      <Routes>
        <Route path="/" element={<Login />} />
        <Route path="/rack/create/:lastRack" element={<CreationRack />} />
        <Route path="/login" element={<Login />} />
        <Route
          path="/journaux-mouvements/:journalId/affectation-stock"
          element={<NewAffectationStock />}
        />

        {/* Pages connectées : elles reçoivent toutes le panneau d'activité. */}
        <Route element={<AvecPanneauActivite />}>
          <Route path="/accueil" element={<Accueil />} />
          <Route path="/article" element={<NewListeArticle2 />} />

          {/* Réservé à l'administrateur (même règle que le menu et que le serveur). */}
          <Route element={<RouteProtegee roles={["ADMIN"]} />}>
            <Route path="/users" element={<ListeUtilisateur />} />
            <Route path="/activites" element={<NewActivites />} />
            <Route path="/users/create" element={<CreateUtilisateur />} />
            <Route path="/referentiels" element={<Referentiels />} />
            <Route path="/parametrage-suggestion" element={<ParametrageSuggestion />} />
            <Route path="/users/reinitialisation/:id" element={<ReinitialisationMotDePasse />} />
            <Route path="/journaux-mouvements" element={<NewListeJournal />} />
            <Route path="/journaux-mouvements/:id" element={<ControleJournal />} />
            <Route path="/createListeArticle/:id" element={<CreateCommande />} />
            <Route path="/sortie/:id" element={<AffectationSortie />} />
            <Route path="/rack" element={<RackView />} />
            <Route path="/documents" element={<Documents />} />
            <Route path="/bons" element={<GenererBon />} />
          </Route>

          {/* Inventaires : auditeur. */}
          <Route element={<RouteProtegee roles={["AUDITEUR"]} />}>
            <Route path="/inventaire/:id" element={<Inventaire />} />
            <Route path="/inventaires" element={<ListeInventaire />} />
            <Route path="/recapitulatif/:id" element={<Recapitulatif />} />
          </Route>

          <Route path="/type-conditionnement" element={<ListeTypeConditionnement />} />
          <Route path="/article-conditionnements" element={<ListeConditionnement2 />} />
          <Route path="/palettes-conditionnements/create" element={<CreatePaletteConditionnement />} />
          <Route path="/types-mouvements-journal" element={<ListeTypeMouvementJournal />} />
          <Route path="/user/:id" element={<Profil />} />
          <Route
            path="/journaux-mouvements/:journalId/entree-stock/recapitulatif"
            element={<RecapitulatifEntreeStock />}
          />

          {/* Pages liées entre elles par les onglets des listes (articles, conditionnements, journaux). */}
          <Route path="/new/journaux-mouvements" element={<NewListeJournal />} />
          <Route path="/new/2/conditionnements" element={<NewListeConditionnement2 />} />
          <Route path="/new/referentiels" element={<NewReferentiels />} />
        </Route>
      </Routes>
    </BrowserRouter>
  </StrictMode>,
);
