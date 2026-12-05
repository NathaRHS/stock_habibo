import 'package:flutter/material.dart';
import 'package:flutter_application/models/comptage_inventaire.dart';
import 'package:flutter_application/screens/ecran_scan_session.dart';
import 'package:flutter_application/services/scan_service.dart';
import 'package:flutter_application/theme/habibo.dart';
import 'package:flutter_application/widgets/barre_navigation.dart';
import 'package:flutter_application/widgets/bouton_profil.dart';
import 'package:flutter_application/widgets/pastille_filtre.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class EcranChoixEmplacementInventaire extends StatefulWidget {
  const EcranChoixEmplacementInventaire({
    super.key,
    required this.journalId,
    required this.referenceJournal,
    required this.baseUrl,
    required this.accessToken,
  });

  final int journalId;
  final String referenceJournal;
  final String baseUrl;
  final String accessToken;

  @override
  State<EcranChoixEmplacementInventaire> createState() =>
      _EcranChoixEmplacementInventaireState();
}

class _EcranChoixEmplacementInventaireState
    extends State<EcranChoixEmplacementInventaire> {
  final _rechercheRackController = TextEditingController();
  final _rechercheNiveauController = TextEditingController();
  late final ScanService _scanService;

  List<EmplacementInventaire> _emplacements = [];
  List<StockInventaire> _stocks = [];
  Map<int, String> _nomsArticles = {};
  final Set<int> _emplacementsComptes = {};

  int? _emplacementSelectionneId;
  String? _rackFiltre; // null = tous les racks
  bool _racksCroissants = true;
  bool _chargement = true;
  bool _actionEnCours = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _scanService = ScanService(
      baseUrl: widget.baseUrl,
      accessToken: widget.accessToken,
    );
    _chargerDonnees();
  }

  @override
  void dispose() {
    _rechercheRackController.dispose();
    _rechercheNiveauController.dispose();
    super.dispose();
  }

  Future<void> _chargerDonnees() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });

    try {
      final resultats = await Future.wait([
        _scanService.chargerEmplacements(),
        _scanService.chargerStocksParEmplacement(),
        _scanService.chargerArticles(),
      ]);

      if (!mounted) return;
      final emplacements = resultats[0] as List<EmplacementInventaire>;
      final articles = resultats[2] as List<ArticleInventaire>;
      setState(() {
        _emplacements = emplacements;
        _stocks = resultats[1] as List<StockInventaire>;
        _nomsArticles = {
          for (final article in articles) article.id: article.nomArticle,
        };
        if (emplacements.isNotEmpty) {
          _emplacementSelectionneId = emplacements.first.id;
        }
      });
    } on ScanException catch (erreur) {
      if (mounted) setState(() => _erreur = erreur.message);
    } catch (_) {
      if (mounted) {
        setState(() => _erreur = 'Impossible de charger les emplacements.');
      }
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  Future<void> _continuer() async {
    final emplacement = _emplacementSelectionne();
    if (emplacement == null) return;

    final stock = _stockEmplacement(emplacement.id);
    final comptageEnregistre = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EcranScanSession(
          journalId: widget.journalId,
          referenceJournal: widget.referenceJournal,
          typeJournal: 'INVENTAIRE',
          baseUrl: widget.baseUrl,
          accessToken: widget.accessToken,
          emplacementId: emplacement.id,
          nomEmplacement: emplacement.nomEmplacement,
          nomRack: emplacement.nomRack,
          numeroEtage: emplacement.numeroEtage,
          nomArticleAttendu: stock == null
              ? null
              : _nomsArticles[stock.articleId],
          quantiteStockAttendue: stock?.quantiteStock,
        ),
      ),
    );

    if (!mounted || comptageEnregistre != true) return;
    setState(() => _emplacementsComptes.add(emplacement.id));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Comptage enregistré pour ${emplacement.nomEmplacement}.',
        ),
      ),
    );
  }

  Future<void> _terminerParticipation() async {
    final confirmation = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Terminer votre partie ?'),
        content: const Text(
          'Vous ne pourrez plus scanner dans cette session. Elle restera ouverte si un autre opérateur travaille encore.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Soumettre'),
          ),
        ],
      ),
    );

    if (confirmation != true || !mounted) return;
    setState(() {
      _actionEnCours = true;
      _erreur = null;
    });
    try {
      await _scanService.terminerParticipation(journalId: widget.journalId);
      if (mounted) Navigator.pop(context);
    } on ScanException catch (erreur) {
      if (mounted) setState(() => _erreur = erreur.message);
    } catch (_) {
      if (mounted) {
        setState(() => _erreur = 'Impossible de joindre le serveur.');
      }
    } finally {
      if (mounted) setState(() => _actionEnCours = false);
    }
  }

  // ---------------------------------------------------------------- données

  EmplacementInventaire? _emplacementSelectionne() {
    for (final emplacement in _emplacements) {
      if (emplacement.id == _emplacementSelectionneId) return emplacement;
    }
    return null;
  }

  StockInventaire? _stockEmplacement(int emplacementId) {
    for (final stock in _stocks) {
      if (stock.emplacementId == emplacementId && stock.quantiteStock > 0) {
        return stock;
      }
    }
    return null;
  }

  String _articleDe(int emplacementId) {
    final stock = _stockEmplacement(emplacementId);
    return stock == null ? '' : (_nomsArticles[stock.articleId] ?? 'Occupé');
  }

  List<String> get _racks =>
      _emplacements.map((e) => e.nomRack).toSet().toList()..sort();

  bool get _aucunFiltre =>
      _rackFiltre == null &&
      _rechercheRackController.text.trim().isEmpty &&
      _rechercheNiveauController.text.trim().isEmpty;

  /// Emplacements gardés par les filtres et les deux recherches.
  List<EmplacementInventaire> get _emplacementsAffiches {
    final rack = _rechercheRackController.text.trim().toLowerCase();
    final niveau = _rechercheNiveauController.text.trim().toLowerCase();

    return _emplacements.where((emplacement) {
      if (_rackFiltre != null && emplacement.nomRack != _rackFiltre) {
        return false;
      }
      if (rack.isNotEmpty &&
          !emplacement.nomRack.toLowerCase().contains(rack)) {
        return false;
      }
      if (niveau.isEmpty) return true;
      return emplacement.nomEmplacement.toLowerCase().contains(niveau) ||
          'niveau ${emplacement.numeroEtage}'.contains(niveau) ||
          '${emplacement.numeroEtage}' == niveau ||
          _articleDe(emplacement.id).toLowerCase().contains(niveau);
    }).toList();
  }

  void _reinitialiserFiltres() {
    setState(() {
      _rackFiltre = null;
      _rechercheRackController.clear();
      _rechercheNiveauController.clear();
    });
  }

  // ------------------------------------------------------------------ écran

  @override
  Widget build(BuildContext context) {
    final aDesEmplacements = !_chargement && _emplacements.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.white,
      // Le contenu passe sous la barre de navigation flottante.
      extendBody: true,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (aDesEmplacements) _barreAction(),
          BarreNavigation(
            actif: OngletNavigation.journaux,
            onSelection: (_) {},
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _entete(),
            const SizedBox(height: 24),
            Expanded(
              child: Builder(
                builder: (contexteCorps) =>
                    _panneau(MediaQuery.paddingOf(contexteCorps).bottom),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _entete() {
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
          const SizedBox(height: 28),
          const Text(
            'INVENTORING',
            style: TextStyle(
              color: Habibo.texte,
              fontSize: 22,
              fontWeight: FontWeight.w400,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Choisir un emplacement.',
            style: TextStyle(color: Habibo.texte, fontSize: 12),
          ),
          const SizedBox(height: 2),
          Text(
            'Journal ${widget.referenceJournal}',
            style: const TextStyle(color: Habibo.texteSecondaire, fontSize: 11),
          ),
          const SizedBox(height: 14),
          _champRecherche(
            controller: _rechercheRackController,
            hint: 'Rechercher un rack',
            fond: const Color(0xFFEFF1F4),
          ),
        ],
      ),
    );
  }

  Widget _champRecherche({
    required TextEditingController controller,
    required String hint,
    required Color fond,
  }) {
    return SizedBox(
      height: 38,
      child: TextField(
        controller: controller,
        onChanged: (_) => setState(() {}),
        textInputAction: TextInputAction.search,
        style: const TextStyle(color: Habibo.texte, fontSize: 13),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: Habibo.texteDiscret, fontSize: 13),
          prefixIcon: const Icon(
            LucideIcons.search,
            size: 16,
            color: Habibo.texteDiscret,
          ),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Effacer',
                  onPressed: () {
                    controller.clear();
                    setState(() {});
                  },
                  icon: const Icon(
                    LucideIcons.x,
                    size: 16,
                    color: Habibo.texteSecondaire,
                  ),
                ),
          filled: true,
          fillColor: fond,
          contentPadding: EdgeInsets.zero,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(19),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  /// Grand panneau bleu pâle aux angles du haut arrondis.
  Widget _panneau(double bas) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: Habibo.bleuDoux,
        borderRadius: BorderRadius.vertical(top: Radius.circular(44)),
      ),
      clipBehavior: Clip.antiAlias,
      child: RefreshIndicator(
        color: Habibo.bleu,
        onRefresh: _chargerDonnees,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          // Le bas laisse la place à la barre d'action et à la navigation.
          padding: EdgeInsets.fromLTRB(0, 24, 0, bas + 24),
          children: _contenuPanneau(),
        ),
      ),
    );
  }

  List<Widget> _contenuPanneau() {
    const marge = EdgeInsets.symmetric(horizontal: 20);

    if (_chargement) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 64),
          child: Center(child: CircularProgressIndicator(color: Habibo.bleu)),
        ),
      ];
    }

    if (_erreur != null && _emplacements.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 48, 20, 8),
          child: Text(
            _erreur!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Habibo.rouge, fontSize: 15),
          ),
        ),
        Center(
          child: TextButton(
            onPressed: _chargerDonnees,
            style: TextButton.styleFrom(foregroundColor: Habibo.bleu),
            child: const Text('Réessayer'),
          ),
        ),
      ];
    }

    final affiches = _emplacementsAffiches;

    return [
      Padding(padding: marge, child: _barreTitre()),
      const SizedBox(height: 20),
      Padding(padding: marge, child: _filtres()),
      const SizedBox(height: 14),
      Padding(
        padding: marge,
        child: _champRecherche(
          controller: _rechercheNiveauController,
          hint: 'Rechercher un niveau',
          fond: const Color(0xFFD9E5F2),
        ),
      ),
      const SizedBox(height: 26),
      if (affiches.isEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 32, 20, 8),
          child: Text(
            'Aucun emplacement.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Habibo.texteSecondaire, fontSize: 15),
          ),
        )
      else
        ..._sectionsRacks(affiches),
      if (_erreur != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Text(
            _erreur!,
            style: const TextStyle(color: Habibo.rouge, fontSize: 13),
          ),
        ),
      const SizedBox(height: 8),
      Padding(padding: marge, child: _pied()),
    ];
  }

  Widget _barreTitre() {
    return Row(
      children: [
        IconButton(
          tooltip: 'Réinitialiser les filtres',
          onPressed: _aucunFiltre ? null : _reinitialiserFiltres,
          icon: const Icon(LucideIcons.listFilter, size: 26),
          color: Habibo.texte,
          disabledColor: Habibo.texte,
        ),
        const Expanded(
          child: Text(
            'DISPONIBLES',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Habibo.texte,
              fontSize: 18,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
        IconButton(
          tooltip: _racksCroissants ? 'Racks de Z à A' : 'Racks de A à Z',
          onPressed: () => setState(() => _racksCroissants = !_racksCroissants),
          icon: Icon(
            _racksCroissants
                ? LucideIcons.arrowUpRight
                : LucideIcons.arrowDownRight,
            size: 26,
          ),
          color: Habibo.texte,
        ),
      ],
    );
  }

  Widget _filtres() {
    return Row(
      children: [
        PastilleFiltre(
          libelle: 'Tous',
          actif: _rackFiltre == null,
          onTap: () => setState(() => _rackFiltre = null),
        ),
        const SizedBox(width: 8),
        PopupMenuButton<String?>(
          tooltip: 'Filtrer par rack',
          color: Colors.white,
          onSelected: (valeur) => setState(() => _rackFiltre = valeur),
          itemBuilder: (_) => [
            const PopupMenuItem<String?>(
              value: null,
              child: Text('Tous les racks'),
            ),
            for (final rack in _racks)
              PopupMenuItem<String?>(value: rack, child: Text(rack)),
          ],
          child: PastilleFiltre(
            libelle: _rackFiltre ?? 'Rack',
            actif: false,
            surligne: _rackFiltre != null,
            menu: true,
          ),
        ),
      ],
    );
  }

  /// Un bloc par rack : son titre, puis une rangée défilante par niveau.
  List<Widget> _sectionsRacks(List<EmplacementInventaire> affiches) {
    final parRack = <String, List<EmplacementInventaire>>{};
    for (final emplacement in affiches) {
      parRack.putIfAbsent(emplacement.nomRack, () => []).add(emplacement);
    }
    final noms = parRack.keys.toList()..sort();
    if (!_racksCroissants) noms.setAll(0, noms.reversed.toList());

    final widgets = <Widget>[];
    for (final nom in noms) {
      final parNiveau = <int, List<EmplacementInventaire>>{};
      for (final emplacement in parRack[nom]!) {
        parNiveau
            .putIfAbsent(emplacement.numeroEtage, () => [])
            .add(emplacement);
      }
      final niveaux = parNiveau.keys.toList()..sort();

      widgets.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                nom.toUpperCase().startsWith('RACK')
                    ? nom.toUpperCase()
                    : 'RACK ${nom.toUpperCase()}',
                style: const TextStyle(
                  color: Habibo.texte,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${niveaux.length} ${niveaux.length > 1 ? 'niveaux' : 'niveau'}',
                style: const TextStyle(color: Habibo.texte, fontSize: 12),
              ),
            ],
          ),
        ),
      );

      for (final niveau in niveaux) {
        widgets.add(_rangeeNiveau(parNiveau[niveau]!));
        widgets.add(const SizedBox(height: 12));
      }
      widgets.add(const SizedBox(height: 14));
    }
    return widgets;
  }

  /// Les emplacements d'un niveau, en rangée qui défile vers la droite.
  Widget _rangeeNiveau(List<EmplacementInventaire> emplacements) {
    return SizedBox(
      height: 84,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: emplacements.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) => _carteEmplacement(emplacements[index]),
      ),
    );
  }

  Widget _carteEmplacement(EmplacementInventaire emplacement) {
    final selectionne = emplacement.id == _emplacementSelectionneId;
    final dejaCompte = _emplacementsComptes.contains(emplacement.id);
    final article = _articleDe(emplacement.id);

    return SizedBox(
      width: 84,
      child: Material(
        color: Habibo.bleu,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () =>
              setState(() => _emplacementSelectionneId = emplacement.id),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 10, 8, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              // Emplacement choisi : liseré jaune, comme l'onglet actif.
              border: selectionne
                  ? Border.all(color: Habibo.jaune, width: 2)
                  : null,
            ),
            child: Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      emplacement.nomEmplacement,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Text(
                        article.isEmpty ? 'Libre' : article,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ),
                if (dejaCompte)
                  const Positioned(
                    right: 0,
                    top: 0,
                    child: Icon(
                      LucideIcons.circleCheck,
                      size: 16,
                      color: Habibo.jaune,
                      semanticLabel: 'Déjà compté',
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Petite légende des repères de la grille.
  Widget _pied() {
    return Column(
      children: [
        const Text(
          'Liseré jaune : emplacement choisi · Coche : déjà compté',
          textAlign: TextAlign.center,
          style: TextStyle(color: Habibo.texteSecondaire, fontSize: 11),
        ),
      ],
    );
  }

  /// Rappel de l'emplacement choisi et bouton pour passer au comptage.
  Widget _barreAction() {
    final emplacement = _emplacementSelectionne();
    final stock = emplacement == null
        ? null
        : _stockEmplacement(emplacement.id);
    final article = stock == null ? null : _nomsArticles[stock.articleId];

    final resume = emplacement == null
        ? 'Choisissez une case dans la grille'
        : stock == null
        ? '${emplacement.nomRack} · Niveau ${emplacement.numeroEtage} · Libre'
        : '${article ?? 'Article inconnu'} · ${stock.quantiteStock} pièces '
              'attendues · ${emplacement.nomRack} · Niveau ${emplacement.numeroEtage}';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(Habibo.marge, 14, Habibo.marge, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            resume,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Habibo.texteSecondaire, fontSize: 12),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              onPressed: _actionEnCours || emplacement == null
                  ? null
                  : _continuer,
              style: FilledButton.styleFrom(
                backgroundColor: Habibo.bleu,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                'Continuer avec ${emplacement?.nomEmplacement ?? ''}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          TextButton(
            onPressed: _actionEnCours ? null : _terminerParticipation,
            style: TextButton.styleFrom(
              foregroundColor: Habibo.bleu,
              minimumSize: const Size.fromHeight(40),
            ),
            child: const Text('J’ai terminé ma partie'),
          ),
        ],
      ),
    );
  }
}
