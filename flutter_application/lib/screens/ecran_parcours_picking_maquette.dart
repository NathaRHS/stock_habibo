import 'package:flutter/material.dart';
import 'package:flutter_application/models/ligne_picking.dart';
import 'package:flutter_application/models/scan_ligne_response.dart';
import 'package:flutter_application/screens/ecran_scan_sortie_maquette.dart';
import 'package:flutter_application/services/picking_service.dart';
import 'package:flutter_application/theme/habibo.dart';
import 'package:flutter_application/widgets/barre_navigation.dart';
import 'package:flutter_application/widgets/bouton_profil.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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
  /// Emplacements affichés par page du parcours (2 rangées de 5).
  static const _parPage = 10;

  static const _bleuTexte = Color(0xFF1970DF);

  late final PickingService _pickingService;
  List<LignePicking> _etapes = [];
  bool _chargement = true;
  bool _scanEnCours = false;
  String? _erreur;

  bool _overlayOuvert = false;
  int _etapeSelectionnee = 0;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _pickingService = PickingService(
      baseUrl: widget.baseUrl,
      accessToken: widget.accessToken,
    );
    _chargerParcours();
  }

  Future<void> _chargerParcours() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final parcoursActif = await _pickingService.chargerParcoursActif(
        journalId: widget.journalId,
      );

      final List<LignePicking> lignes;
      if (parcoursActif != null) {
        lignes = parcoursActif;
      } else {
        lignes = await _pickingService.genererMeilleurParcours(
          journalId: widget.journalId,
          userId: widget.userId,
          rackDepartId: widget.rackDepartId,
        );
      }
      if (!mounted) return;
      setState(() {
        _etapes = lignes;
        final premiereNonTerminee = lignes.indexWhere(
          (ligne) => !_estTerminee(ligne.statut),
        );
        _allerALEtape(premiereNonTerminee >= 0 ? premiereNonTerminee : 0);
      });
    } catch (erreur) {
      if (!mounted) return;
      setState(() {
        _erreur = erreur.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  void _ouvrirProgression() {
    setState(() => _overlayOuvert = true);
  }

  void _fermerProgression() {
    setState(() => _overlayOuvert = false);
  }

  void _selectionnerEtape(int index) {
    setState(() => _allerALEtape(index));
  }

  /// Sélectionne une étape et affiche la page du parcours qui la contient.
  /// À appeler dans un setState.
  void _allerALEtape(int index) {
    _etapeSelectionnee = index;
    _page = index ~/ _parPage;
  }

  int get _nombrePages => (_etapes.length / _parPage).ceil().clamp(1, 999);

  /// Part des étapes terminées, entre 0 et 1.
  double get _progression => _etapes.isEmpty
      ? 0
      : _etapes.where((e) => _estTerminee(e.statut)).length / _etapes.length;

  String _formaterDate(DateTime date) {
    final jour = date.day.toString().padLeft(2, '0');
    final mois = date.month.toString().padLeft(2, '0');
    return '$jour/$mois/${date.year}';
  }

  Future<void> _scannerEtape() async {
    final etape = _etapes[_etapeSelectionnee];
    setState(() => _scanEnCours = true);
    final resultat = await Navigator.of(context).push<ScanLigneResponse>(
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
      if (resultat?.ligneTerminee == true) {
        _etapes[_etapeSelectionnee] = etape.copierAvec(statut: 'PRELEVEE');
        final prochaine = _etapes.indexWhere(
          (ligne) => !_estTerminee(ligne.statut),
        );
        if (prochaine >= 0) _allerALEtape(prochaine);
      }
    });
    if (resultat != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            resultat.ligneTerminee
                ? 'Prélèvement terminé.'
                : '${resultat.quantiteRestante} conditionnement(s) restant(s).',
          ),
        ),
      );
    }
  }

  /// Une ligne n'a plus rien a faire quand elle est prelevee, impossible ou
  /// annulee. Seules RESERVEE et EN_COURS attendent encore l'operateur.
  bool _estTerminee(String statut) =>
      statut == 'PRELEVEE' || statut == 'IMPOSSIBLE' || statut == 'ANNULEE';

  /// "Aucun produit ici" : l'operateur constate qu'il n'y a rien (ou plus rien)
  /// a cet emplacement. Aucun stock n'est modifie : la ligne est fermee et le
  /// manque sera repris dans un nouveau bon a la validation de la sortie.
  Future<void> _declarerAucunProduit() async {
    final etape = _etapes[_etapeSelectionnee];

    final confirme = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Aucun produit à ${etape.nomEmplacement} ?'),
        content: const Text(
          'Aucune quantité ne sera retirée du stock. Ce qui manque sera repris '
          'dans un nouveau bon quand l’administrateur validera la sortie.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Aucun produit'),
          ),
        ],
      ),
    );
    if (confirme != true || !mounted) return;

    setState(() => _scanEnCours = true);
    try {
      final resultat = await _pickingService.declarerImpossible(
        lignePickingId: etape.id,
      );
      if (!mounted) return;

      setState(() {
        // Une partie deja prelevee : la ligne est terminee avec ce qui a ete pris.
        _etapes[_etapeSelectionnee] = etape.copierAvec(
          statut: resultat.quantitePreleveeAuTotal > 0
              ? 'PRELEVEE'
              : 'IMPOSSIBLE',
        );
        final prochaine = _etapes.indexWhere(
          (ligne) => !_estTerminee(ligne.statut),
        );
        if (prochaine >= 0) _allerALEtape(prochaine);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ligne fermée : aucun produit.')),
      );
    } catch (erreur) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(erreur.toString().replaceFirst('Exception: ', '')),
        ),
      );
    } finally {
      if (mounted) setState(() => _scanEnCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_chargement) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_erreur != null) {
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
    if (_etapes.isEmpty) {
      // Aucun stock disponible : le serveur n'a cree aucun picking.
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
    final etape = _etapes[_etapeSelectionnee];

    return Scaffold(
      backgroundColor: Colors.white,
      // Le contenu passe sous la barre de navigation flottante.
      extendBody: true,
      bottomNavigationBar: BarreNavigation(
        actif: OngletNavigation.journaux,
        onSelection: (_) {},
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 492),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _construirePage(etape),
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: !_overlayOuvert,
                  child: AnimatedOpacity(
                    opacity: _overlayOuvert ? 1 : 0,
                    duration: const Duration(milliseconds: 240),
                    child: GestureDetector(
                      onTap: _fermerProgression,
                      child: Container(color: Colors.black12),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 64,
                right: 64,
                child: IgnorePointer(
                  ignoring: !_overlayOuvert,
                  child: AnimatedSlide(
                    offset: _overlayOuvert
                        ? Offset.zero
                        : const Offset(0, -1.25),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeInOutCubic,
                    child: _construireOverlayCommandes(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _construirePage(LignePicking etape) {
    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _construireEntete(),
                const SizedBox(height: 20),
                _construireTitre(),
                const SizedBox(height: 24),
                _construirePagination(),
                const SizedBox(height: 22),
                _construireParcours(),
                const SizedBox(height: 26),
                _construireProgression(),
              ],
            ),
          ),
          // La fiche remplit le reste de l'écran, jusqu'en bas.
          SliverFillRemaining(
            hasScrollBody: false,
            child: Builder(
              builder: (contexteCorps) => _construireFiche(
                etape,
                MediaQuery.paddingOf(contexteCorps).bottom,
              ),
            ),
          ),
        ],
      ),
    );
  }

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

  Widget _construireTitre() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: Habibo.marge),
      child: Row(
        children: [
          _EtoilesPleines(),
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
                    fontWeight: FontWeight.w400,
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

  /// Une pastille par page du parcours : bleue pour la page affichée.
  Widget _construirePagination() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < _nombrePages; i++) ...[
          if (i > 0) Container(width: 36, height: 1.5, color: Habibo.texte),
          GestureDetector(
            onTap: () => setState(() => _page = i),
            behavior: HitTestBehavior.opaque,
            child: Semantics(
              button: true,
              label: 'Page ${i + 1}',
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: i == _page ? Habibo.bleu : Habibo.texte,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _construireParcours() {
    final debut = _page * _parPage;
    final fin = (debut + _parPage).clamp(0, _etapes.length);
    final visibles = _etapes.sublist(debut, fin);

    final lignes = <Widget>[];
    for (var i = 0; i < visibles.length; i += 5) {
      final finLigne = (i + 5).clamp(0, visibles.length);
      lignes.add(
        _LigneParcours(
          etapes: visibles.sublist(i, finLigne),
          indexDepart: debut + i,
          indexSelectionne: _etapeSelectionnee,
          onSelection: _selectionnerEtape,
          estTerminee: _estTerminee,
        ),
      );
      if (finLigne < visibles.length) lignes.add(const SizedBox(height: 16));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Habibo.marge),
      child: Column(children: lignes),
    );
  }

  /// Barre jaune de progression (étapes terminées) et accès au détail.
  Widget _construireProgression() {
    final progression = _progression;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Habibo.marge),
      child: Align(
        alignment: Alignment.center,
        child: FractionallySizedBox(
          widthFactor: 0.62,
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 24,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: ColoredBox(
                          color: Habibo.bleu.withValues(alpha: 0.35),
                        ),
                      ),
                      Positioned.fill(
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: progression.clamp(0.0, 1.0),
                          child: const ColoredBox(color: Habibo.jaune),
                        ),
                      ),
                      Positioned.fill(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 10),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${(progression * 100).round()}%',
                              style: const TextStyle(
                                color: Habibo.texte,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Center(
                child: SizedBox(
                  height: 32,
                  child: FilledButton(
                    onPressed: _ouvrirProgression,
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
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Panneau bleu pâle du bas : l'article, la carte de quantité et les actions.
  Widget _construireFiche(LignePicking etape, double bas) {
    final terminee = _estTerminee(etape.statut);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 28, left: 12, right: 12),
      padding: EdgeInsets.fromLTRB(20, 28, 20, bas + 24),
      decoration: const BoxDecoration(
        color: Habibo.bleuDoux,
        borderRadius: BorderRadius.vertical(top: Radius.circular(44)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            textAlign: TextAlign.center,
            TextSpan(
              style: const TextStyle(color: Habibo.texte, fontSize: 18),
              children: [
                TextSpan(text: '${etape.nomArticle} - '),
                TextSpan(
                  text: '${etape.quantitePiecesAPrelever}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Emplacement ${etape.nomEmplacement} · Ordre ${etape.ordrePassage}',
            style: const TextStyle(color: Habibo.texteSecondaire, fontSize: 12),
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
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
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${etape.quantiteConditionnementsAPrelever}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 40,
                              fontWeight: FontWeight.w500,
                              height: 1.1,
                            ),
                          ),
                          const TextSpan(
                            text: '  packs',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        'DLV ${_formaterDate(etape.dlv)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _scanEnCours || terminee ? null : _scannerEtape,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Habibo.bleu,
                disabledBackgroundColor: Colors.white,
                disabledForegroundColor: Habibo.texteSecondaire,
                elevation: 3,
                shadowColor: Colors.black.withValues(alpha: 0.2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (!terminee) ...[
                    const Icon(LucideIcons.scanLine, size: 20),
                    const SizedBox(width: 10),
                  ],
                  Text(
                    switch (etape.statut) {
                      'PRELEVEE' => 'Prélevé',
                      'IMPOSSIBLE' => 'Aucun produit',
                      'ANNULEE' => 'Annulée',
                      _ => 'Scanner',
                    },
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Seulement tant que la ligne attend l'operateur.
          if (!terminee) ...[
            const SizedBox(height: 6),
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
        ],
      ),
    );
  }

  Widget _construireOverlayCommandes() {
    return Material(
      color: Colors.white.withValues(alpha: 0.88),
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(33)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 431,
        child: Column(
          children: [
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              color: Colors.white,
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Liste des commandes',
                      style: TextStyle(fontSize: 19),
                    ),
                  ),
                  IconButton(
                    onPressed: _fermerProgression,
                    color: _bleuTexte,
                    iconSize: 15,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                itemCount: _etapes.length,
                itemBuilder: (context, index) {
                  final etape = _etapes[index];
                  final terminee = _estTerminee(etape.statut);
                  return SizedBox(
                    height: 43,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 108,
                          child: Text(
                            etape.nomArticle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _bleuTexte,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Expanded(
                          child: _ProgressionCommande(
                            progression: terminee ? 1 : 0,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${etape.quantiteConditionnementsAPrelever} packs',
                          style: const TextStyle(
                            color: _bleuTexte,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Une rangée de cinq emplacements au plus, reliés par un trait. Les places
/// libres d'une dernière rangée incomplète restent vides pour garder l'alignement.
class _LigneParcours extends StatelessWidget {
  const _LigneParcours({
    required this.etapes,
    required this.indexDepart,
    required this.indexSelectionne,
    required this.onSelection,
    required this.estTerminee,
  });

  static const _places = 5;

  final List<LignePicking> etapes;
  final int indexDepart;
  final int indexSelectionne;
  final ValueChanged<int> onSelection;
  final bool Function(String statut) estTerminee;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var place = 0; place < _places; place++) ...[
          if (place < etapes.length)
            _NoeudParcours(
              code: etapes[place].nomEmplacement,
              selectionne: indexDepart + place == indexSelectionne,
              termine: estTerminee(etapes[place].statut),
              onTap: () => onSelection(indexDepart + place),
            )
          else
            const SizedBox(width: _NoeudParcours.taille),
          if (place < _places - 1)
            Expanded(
              child: place + 1 < etapes.length
                  ? Container(height: 1.5, color: Habibo.texte)
                  : const SizedBox.shrink(),
            ),
        ],
      ],
    );
  }
}

class _NoeudParcours extends StatelessWidget {
  const _NoeudParcours({
    required this.code,
    required this.selectionne,
    required this.termine,
    required this.onTap,
  });

  static const taille = 54.0;
  static const hauteur = 40.0;

  final String code;
  final bool selectionne;
  final bool termine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: taille,
      height: hauteur,
      child: Material(
        color: selectionne
            ? Habibo.bleu
            : termine
            ? const Color(0xFFDADDE3)
            : const Color(0xFFB9BCC5),
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  code,
                  style: TextStyle(
                    color: selectionne
                        ? Colors.white
                        : Habibo.texte.withValues(alpha: termine ? 0.45 : 0.85),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Grande étoile à quatre branches et petite étoile en bas à droite, pleines.
class _EtoilesPleines extends StatelessWidget {
  const _EtoilesPleines();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 36,
      height: 36,
      child: CustomPaint(painter: _PeintreEtoiles()),
    );
  }
}

class _PeintreEtoiles extends CustomPainter {
  const _PeintreEtoiles();

  /// Étoile à quatre branches aux côtés creusés, centrée en [centre].
  Path _etoile(Offset centre, double rayon) {
    final creux = rayon * 0.22;
    final chemin = Path()..moveTo(centre.dx, centre.dy - rayon);
    chemin.quadraticBezierTo(
      centre.dx + creux,
      centre.dy - creux,
      centre.dx + rayon,
      centre.dy,
    );
    chemin.quadraticBezierTo(
      centre.dx + creux,
      centre.dy + creux,
      centre.dx,
      centre.dy + rayon,
    );
    chemin.quadraticBezierTo(
      centre.dx - creux,
      centre.dy + creux,
      centre.dx - rayon,
      centre.dy,
    );
    chemin.quadraticBezierTo(
      centre.dx - creux,
      centre.dy - creux,
      centre.dx,
      centre.dy - rayon,
    );
    return chemin..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final pinceau = Paint()..color = Habibo.bleu;
    canvas.drawPath(
      _etoile(Offset(size.width * 0.4, size.height * 0.5), size.width * 0.4),
      pinceau,
    );
    canvas.drawPath(
      _etoile(Offset(size.width * 0.82, size.height * 0.82), size.width * 0.17),
      pinceau,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter ancien) => false;
}

class _ProgressionCommande extends StatelessWidget {
  const _ProgressionCommande({required this.progression});

  final double progression;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 6,
        child: LinearProgressIndicator(
          value: progression,
          color: const Color(0xFF3688ED),
          backgroundColor: const Color(0xFFD7D7D7),
        ),
      ),
    );
  }
}
