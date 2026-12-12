import 'package:flutter/material.dart';
import 'package:flutter_application/models/ligne_picking.dart';
import 'package:flutter_application/models/scan_ligne_response.dart';
import 'package:flutter_application/screens/ecran_scan_sortie_maquette.dart';
import 'package:flutter_application/services/picking_service.dart';
import 'package:flutter_application/theme/habibo.dart';
import 'package:flutter_application/widgets/barre_navigation.dart';
import 'package:flutter_application/widgets/bouton_profil.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

// Page du parcours de picking : l'opérateur voit les emplacements à visiter,
// choisit une étape, puis scanne les produits.

class EcranParcoursPickingMaquette extends StatefulWidget {
  const EcranParcoursPickingMaquette({
    super.key,
    required this.baseUrl,
    required this.accessToken,
    required this.journalId,
    required this.userId,
    this.rackDepartId = 1,
  });

  final String baseUrl;
  final String accessToken;
  final int journalId;
  final int userId;
  final int rackDepartId;

  @override
  State<EcranParcoursPickingMaquette> createState() =>
      _EcranParcoursPickingMaquetteState();
}

class _EcranParcoursPickingMaquetteState
    extends State<EcranParcoursPickingMaquette> {
  // Couleurs et tailles utilisées plusieurs fois.
  static const Color _bleuTexte = Color(0xFF1970DF);
  static const Color _grisTermine = Color(0xFFDADDE3);
  static const Color _grisAFaire = Color(0xFFB9BCC5);
  static const double _largeurCase = 54;
  static const double _hauteurCase = 40;
  static const int _casesParRangee = 5;

  late final PickingService _pickingService;

  // Les étapes du parcours (une étape = un emplacement à visiter).
  List<LignePicking> _etapes = [];

  // Position de l'étape choisie dans la liste _etapes.
  int _etapeSelectionnee = 0;

  bool _chargement = true;
  bool _scanEnCours = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _pickingService = PickingService(
      baseUrl: widget.baseUrl,
      accessToken: widget.accessToken,
    );
    _chargerParcours();
  }

  // ---------------------------------------------------------------------------
  // Fonctions utilitaires
  // ---------------------------------------------------------------------------

  // Une étape est terminée quand elle est prélevée, impossible ou annulée.
  bool _estTerminee(String statut) {
    if (statut == 'PRELEVEE') return true;
    if (statut == 'IMPOSSIBLE') return true;
    if (statut == 'ANNULEE') return true;
    return false;
  }

  // Position de la première étape pas encore terminée (-1 s'il n'y en a plus).
  int _premiereEtapeATraiter() {
    for (int i = 0; i < _etapes.length; i++) {
      if (!_estTerminee(_etapes[i].statut)) {
        return i;
      }
    }
    return -1;
  }

  // Progression entre 0 et 1 (exemple : 3 étapes finies sur 6 = 0.5).
  double _calculerProgression() {
    if (_etapes.isEmpty) return 0;
    int nombreTerminees = 0;
    for (int i = 0; i < _etapes.length; i++) {
      if (_estTerminee(_etapes[i].statut)) {
        nombreTerminees++;
      }
    }
    return nombreTerminees / _etapes.length;
  }

  // Transforme une date en texte : 2026-12-09 devient 09/12/2026.
  String _formaterDate(DateTime date) {
    String jour = date.day.toString().padLeft(2, '0');
    String mois = date.month.toString().padLeft(2, '0');
    return '$jour/$mois/${date.year}';
  }

  // Texte du gros bouton blanc selon le statut de l'étape.
  String _texteDuBouton(String statut) {
    if (statut == 'PRELEVEE') return 'Prélevé';
    if (statut == 'IMPOSSIBLE') return 'Aucun produit';
    if (statut == 'ANNULEE') return 'Annulée';
    return 'Scanner';
  }

  // Enlève le mot "Exception: " devant un message d'erreur.
  String _messageErreur(Object erreur) {
    return erreur.toString().replaceFirst('Exception: ', '');
  }

  // Affiche un petit message en bas de l'écran.
  void _afficherMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  // Charge le parcours déjà créé, ou en génère un nouveau.
  Future<void> _chargerParcours() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });

    try {
      List<LignePicking>? lignes = await _pickingService.chargerParcoursActif(
        journalId: widget.journalId,
      );

      // null = aucun parcours existant : on le génère.
      lignes ??= await _pickingService.genererMeilleurParcours(
        journalId: widget.journalId,
        userId: widget.userId,
        rackDepartId: widget.rackDepartId,
      );

      if (!mounted) return;
      setState(() {
        _etapes = lignes!;
        int premiere = _premiereEtapeATraiter();
        if (premiere >= 0) {
          _etapeSelectionnee = premiere;
        } else {
          _etapeSelectionnee = 0;
        }
      });
    } catch (erreur) {
      if (!mounted) return;
      setState(() {
        _erreur = _messageErreur(erreur);
      });
    } finally {
      if (mounted) {
        setState(() {
          _chargement = false;
        });
      }
    }
  }

  // Quand on touche une case du parcours.
  void _choisirEtape(int position) {
    setState(() {
      _etapeSelectionnee = position;
    });
  }

  // Après un prélèvement : on passe à la prochaine étape à faire.
  // À appeler à l'intérieur d'un setState.
  void _passerALaEtapeSuivante() {
    int suivante = _premiereEtapeATraiter();
    if (suivante >= 0) {
      _etapeSelectionnee = suivante;
    }
  }

  // Ouvre l'écran de scan pour l'étape choisie.
  Future<void> _scannerEtape() async {
    LignePicking etape = _etapes[_etapeSelectionnee];

    setState(() {
      _scanEnCours = true;
    });

    // On attend que l'écran de scan se ferme : il renvoie un résultat.
    ScanLigneResponse? resultat = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EcranScanSortieMaquette(
          baseUrl: widget.baseUrl,
          accessToken: widget.accessToken,
          ligne: etape,
        ),
      ),
    );

    if (!mounted) return;

    setState(() {
      _scanEnCours = false;
      if (resultat != null && resultat.ligneTerminee) {
        _etapes[_etapeSelectionnee] = etape.copierAvec(statut: 'PRELEVEE');
        _passerALaEtapeSuivante();
      }
    });

    if (resultat == null) return;

    if (resultat.ligneTerminee) {
      _afficherMessage('Prélèvement terminé.');
    } else {
      _afficherMessage(
        '${resultat.quantiteRestante} conditionnement(s) restant(s).',
      );
    }
  }

  // Bouton "Aucun produit ici" : la ligne est fermée sans toucher au stock.
  Future<void> _declarerAucunProduit() async {
    LignePicking etape = _etapes[_etapeSelectionnee];

    // 1. On demande confirmation.
    bool? confirme = await showDialog<bool>(
      context: context,
      builder: (BuildContext contexteDialogue) {
        return AlertDialog(
          title: Text('Aucun produit à ${etape.nomEmplacement} ?'),
          content: const Text(
            'Aucune quantité ne sera retirée du stock. Ce qui manque sera '
            'repris dans un nouveau bon quand l’administrateur validera la '
            'sortie.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(contexteDialogue, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(contexteDialogue, true),
              child: const Text('Aucun produit'),
            ),
          ],
        );
      },
    );

    if (confirme != true) return;
    if (!mounted) return;

    // 2. On prévient le serveur.
    setState(() {
      _scanEnCours = true;
    });

    try {
      ScanLigneResponse resultat = await _pickingService.declarerImpossible(
        lignePickingId: etape.id,
      );
      if (!mounted) return;

      // Si une partie a déjà été prélevée, la ligne est "PRELEVEE".
      String nouveauStatut = 'IMPOSSIBLE';
      if (resultat.quantitePreleveeAuTotal > 0) {
        nouveauStatut = 'PRELEVEE';
      }

      setState(() {
        _etapes[_etapeSelectionnee] = etape.copierAvec(statut: nouveauStatut);
        _passerALaEtapeSuivante();
      });
      _afficherMessage('Ligne fermée : aucun produit.');
    } catch (erreur) {
      if (!mounted) return;
      _afficherMessage(_messageErreur(erreur));
    } finally {
      if (mounted) {
        setState(() {
          _scanEnCours = false;
        });
      }
    }
  }

  // Ouvre la fenêtre "Liste des commandes" (progression globale).
  void _ouvrirListeCommandes() {
    showDialog<void>(
      context: context,
      builder: (BuildContext contexteDialogue) {
        return Dialog(
          backgroundColor: Colors.white,
          child: SizedBox(
            height: 431,
            child: Column(
              children: [
                // Titre + bouton fermer
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 6, 0),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Liste des commandes',
                          style: TextStyle(fontSize: 19),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(contexteDialogue),
                        icon: const Icon(Icons.close, color: _bleuTexte),
                      ),
                    ],
                  ),
                ),
                // Une ligne par étape
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                    children: _construireLignesCommandes(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Affichage
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    // Cas 1 : chargement en cours.
    if (_chargement) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    // Cas 2 : le serveur a répondu par une erreur.
    if (_erreur != null) {
      return _ecranErreur();
    }

    // Cas 3 : aucune étape à faire.
    if (_etapes.isEmpty) {
      return _ecranVide();
    }

    // Cas 4 : l'écran normal.
    LignePicking etape = _etapes[_etapeSelectionnee];
    double espaceBarre = 104 + MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: Colors.white,
      extendBody: true, // le contenu passe sous la barre de navigation
      bottomNavigationBar: BarreNavigation(
        actif: OngletNavigation.journaux,
        onSelection: (_) {},
      ),
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _construireEntete(),
              const SizedBox(height: 20),
              _construireTitre(),
              const SizedBox(height: 30),
              _construireParcours(),
              const SizedBox(height: 26),
              _construireProgression(),
              _construireFiche(etape, espaceBarre),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ecranErreur() {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_erreur!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _chargerParcours,
                child: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ecranVide() {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.inventory_2_outlined,
                size: 48,
                color: Color(0xFF909090),
              ),
              const SizedBox(height: 16),
              const Text(
                'Rien à prélever',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              const Text(
                'Aucun stock n’est disponible pour ces commandes. '
                'L’administrateur validera la sortie : le manque sera repris '
                'dans un nouveau bon.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Retour'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Haut de page : "HABIBO GROUP", profil et flèche retour.
  Widget _construireEntete() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Habibo.marge, 16, Habibo.marge, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'HABIBO GROUP',
                style: TextStyle(
                  color: Habibo.texte,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              BoutonProfil(taille: 38, plein: true),
            ],
          ),
          const SizedBox(height: 8),
          IconButton(
            tooltip: 'Retour',
            onPressed: () => Navigator.of(context).maybePop(),
            padding: EdgeInsets.zero,
            alignment: Alignment.centerLeft,
            icon: const Icon(
              LucideIcons.arrowLeft,
              size: 28,
              color: Habibo.bleu,
            ),
          ),
        ],
      ),
    );
  }

  // Titre : une étoile + "MEILLEUR EMPLACEMENT".
  Widget _construireTitre() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: Habibo.marge),
      child: Row(
        children: [
          Icon(LucideIcons.sparkles, size: 34, color: Habibo.texte),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'MEILLEUR EMPLACEMENT',
                  style: TextStyle(
                    color: Habibo.texte,
                    fontSize: 22,
                    letterSpacing: -0.3,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Triage par ordre.',
                  style: TextStyle(color: Habibo.texte, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Le parcours : des rangées de 5 cases, posées les unes sous les autres.
  // Exemple avec 7 étapes : rangée 1 = étapes 0 à 4, rangée 2 = étapes 5 et 6.
  Widget _construireParcours() {
    List<Widget> rangees = [];

    // On avance de 5 en 5 : 0, 5, 10, ...
    for (int debut = 0; debut < _etapes.length; debut += _casesParRangee) {
      if (debut > 0) {
        rangees.add(const SizedBox(height: 16));
      }
      rangees.add(_construireRangee(debut));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Habibo.marge),
      child: Column(children: rangees),
    );
  }

  // Une rangée : case, trait, case, trait, ... (5 cases au maximum).
  // [debut] est la position de la première étape de la rangée.
  Widget _construireRangee(int debut) {
    List<Widget> elements = [];

    for (int place = 0; place < _casesParRangee; place++) {
      int position = debut + place;

      // La case (ou une place vide si l'étape n'existe pas).
      if (position < _etapes.length) {
        elements.add(_construireCase(position));
      } else {
        elements.add(const SizedBox(width: _largeurCase));
      }

      // Le trait entre cette case et la suivante (sauf après la 5e case).
      if (place < _casesParRangee - 1) {
        bool etapeSuivanteExiste = position + 1 < _etapes.length;
        if (etapeSuivanteExiste) {
          elements.add(
            Expanded(child: Container(height: 1.5, color: Habibo.texte)),
          );
        } else {
          elements.add(const Expanded(child: SizedBox()));
        }
      }
    }

    return Row(children: elements);
  }

  // Une case du parcours : affiche le nom de l'emplacement.
  Widget _construireCase(int position) {
    LignePicking etape = _etapes[position];
    bool estChoisie = position == _etapeSelectionnee;
    bool estTerminee = _estTerminee(etape.statut);

    // Couleur du fond et du texte selon l'état de la case.
    Color couleurFond = _grisAFaire;
    Color couleurTexte = Habibo.texte.withValues(alpha: 0.85);
    if (estChoisie) {
      couleurFond = Habibo.bleu;
      couleurTexte = Colors.white;
    } else if (estTerminee) {
      couleurFond = _grisTermine;
      couleurTexte = Habibo.texte.withValues(alpha: 0.45);
    }

    return GestureDetector(
      onTap: () => _choisirEtape(position),
      child: Container(
        width: _largeurCase,
        height: _hauteurCase,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: couleurFond,
          borderRadius: BorderRadius.circular(8),
        ),
        // FittedBox réduit le texte s'il est trop long pour la case.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            etape.nomEmplacement,
            style: TextStyle(
              color: couleurTexte,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  // Barre de progression jaune + bouton "Voir la progression globale".
  Widget _construireProgression() {
    double progression = _calculerProgression();
    int pourcentage = (progression * 100).round();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 60),
      child: Column(
        children: [
          Text(
            '$pourcentage%',
            style: const TextStyle(
              color: Habibo.texte,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: progression,
            minHeight: 24,
            borderRadius: BorderRadius.circular(6),
            color: Habibo.jaune,
            backgroundColor: Habibo.bleu.withValues(alpha: 0.35),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 32,
            child: FilledButton(
              onPressed: _ouvrirListeCommandes,
              style: FilledButton.styleFrom(
                backgroundColor: Habibo.bleu,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                textStyle: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Voir la progression globale'),
            ),
          ),
        ],
      ),
    );
  }

  // Panneau bleu pâle du bas : l'article, la quantité et les boutons.
  Widget _construireFiche(LignePicking etape, double espaceBas) {
    bool terminee = _estTerminee(etape.statut);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 28, left: 12, right: 12),
      padding: EdgeInsets.fromLTRB(20, 28, 20, espaceBas + 24),
      decoration: const BoxDecoration(
        color: Habibo.bleuDoux,
        borderRadius: BorderRadius.vertical(top: Radius.circular(44)),
      ),
      child: Column(
        children: [
          // Nom de l'article et quantité en pièces
          Text(
            '${etape.nomArticle} - ${etape.quantitePiecesAPrelever}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Habibo.texte, fontSize: 18),
          ),
          const SizedBox(height: 6),
          Text(
            'Emplacement ${etape.nomEmplacement} · Ordre ${etape.ordrePassage}',
            style: const TextStyle(color: Habibo.texteSecondaire, fontSize: 12),
          ),
          const SizedBox(height: 18),

          // Carte bleue : quantité à prélever + dates
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Habibo.bleu,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Quantité à prélever',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'DLC ${_formaterDate(etape.dlc)}',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${etape.quantiteConditionnementsAPrelever} packs',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      'DLV ${_formaterDate(etape.dlv)}',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Gros bouton blanc (désactivé si l'étape est terminée)
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: (_scanEnCours || terminee) ? null : _scannerEtape,
              icon: terminee
                  ? const SizedBox()
                  : const Icon(LucideIcons.scanLine, size: 20),
              label: Text(
                _texteDuBouton(etape.statut),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Habibo.bleu,
                disabledBackgroundColor: Colors.white,
                disabledForegroundColor: Habibo.texteSecondaire,
                elevation: 3,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),

          // "Aucun produit ici" : seulement si l'étape n'est pas terminée
          if (!terminee)
            TextButton(
              onPressed: _scanEnCours ? null : _declarerAucunProduit,
              style: TextButton.styleFrom(
                foregroundColor: Habibo.texteSecondaire,
              ),
              child: const Text(
                'Aucun produit ici',
                style: TextStyle(fontSize: 14),
              ),
            ),
        ],
      ),
    );
  }

  // Les lignes de la fenêtre "Liste des commandes" : une ligne par étape.
  List<Widget> _construireLignesCommandes() {
    List<Widget> lignes = [];

    for (int i = 0; i < _etapes.length; i++) {
      LignePicking etape = _etapes[i];

      // Barre pleine (1) si l'étape est terminée, vide (0) sinon.
      double avancement = 0;
      if (_estTerminee(etape.statut)) {
        avancement = 1;
      }

      lignes.add(
        SizedBox(
          height: 43,
          child: Row(
            children: [
              SizedBox(
                width: 108,
                child: Text(
                  etape.nomArticle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _bleuTexte, fontSize: 13),
                ),
              ),
              Expanded(
                child: LinearProgressIndicator(
                  value: avancement,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(4),
                  color: const Color(0xFF3688ED),
                  backgroundColor: const Color(0xFFD7D7D7),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${etape.quantiteConditionnementsAPrelever} packs',
                style: const TextStyle(color: _bleuTexte, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return lignes;
  }
}
