import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application/models/comptage_inventaire.dart';
import 'package:flutter_application/models/detail_journal.dart';
import 'package:flutter_application/screens/ecran_scanner_code_barres.dart';
import 'package:flutter_application/services/scan_service.dart';
import 'package:flutter_application/theme/habibo.dart';
import 'package:flutter_application/widgets/barre_navigation.dart';
import 'package:flutter_application/widgets/formulaire_scan.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class EcranScanSession extends StatefulWidget {
  const EcranScanSession({
    super.key,
    required this.journalId,
    required this.referenceJournal,
    required this.typeJournal,
    required this.baseUrl,
    required this.accessToken,
    this.emplacementId,
    this.nomEmplacement,
    this.nomRack,
    this.numeroEtage,
    this.nomArticleAttendu,
    this.quantiteStockAttendue,
  });

  final int journalId;
  final String referenceJournal;
  final String typeJournal;
  final String baseUrl;
  final String accessToken;
  final int? emplacementId;
  final String? nomEmplacement;
  final String? nomRack;
  final int? numeroEtage;
  final String? nomArticleAttendu;
  final int? quantiteStockAttendue;

  @override
  State<EcranScanSession> createState() => _EcranScanSessionState();
}

class _EcranScanSessionState extends State<EcranScanSession> {
  final _codeBarresController = TextEditingController();
  final _quantiteController = TextEditingController();
  final _quantiteFocusNode = FocusNode();
  final _piecesController = TextEditingController();
  late final ScanService _scanService;

  DateTime? _dlv;
  DateTime? _dlc;

  bool _enregistrementEnCours = false;
  String? _erreur;
  String? _erreurCodeBarres;
  String? _erreurDates;
  String? _erreurQuantite;
  String? _erreurPieces;
  // Réception : une boîte peut ne pas être pleine, on précise alors les pièces.
  bool _boiteIncomplete = false;
  DetailJournal? _dernierDetail;

  // Lots présents dans l'emplacement (inventaire uniquement).
  List<LotEmplacement> _lots = [];

  // Produits du journal (réception uniquement).
  List<DetailJournal> _details = [];
  bool _chargementDetails = false;
  String? _erreurDetails;

  bool get _estInventaire =>
      widget.typeJournal.trim().toUpperCase() == 'INVENTAIRE';

  @override
  void initState() {
    super.initState();
    _scanService = ScanService(
      baseUrl: widget.baseUrl,
      accessToken: widget.accessToken,
    );
    if (!_estInventaire) _chargerDetails();
    if (_estInventaire && widget.emplacementId != null) _chargerLots();
  }

  /// Sans réponse du serveur, l'opérateur tape simplement les dates.
  Future<void> _chargerLots() async {
    try {
      final lots = await _scanService.chargerLotsEmplacement(
        widget.emplacementId!,
      );
      if (mounted) setState(() => _lots = lots);
    } catch (_) {
      // La liste n'est qu'une aide : on ne bloque pas le comptage.
    }
  }

  void _choisirLot(LotEmplacement lot) {
    setState(() {
      _dlc = lot.dlc;
      _dlv = lot.dlv;
      _erreurDates = null;
    });
  }

  bool _memeJour(DateTime? a, DateTime b) =>
      a != null && a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  void dispose() {
    _codeBarresController.dispose();
    _quantiteController.dispose();
    _quantiteFocusNode.dispose();
    _piecesController.dispose();
    super.dispose();
  }

  Future<void> _chargerDetails() async {
    setState(() {
      _chargementDetails = true;
      _erreurDetails = null;
    });

    try {
      final details = await _scanService.chargerDetails(
        journalId: widget.journalId,
      );
      if (!mounted) return;
      setState(() => _details = details.reversed.toList());
    } on ScanException catch (erreur) {
      if (mounted) setState(() => _erreurDetails = erreur.message);
    } catch (_) {
      if (mounted) {
        setState(() => _erreurDetails = 'Impossible de charger les produits.');
      }
    } finally {
      if (mounted) setState(() => _chargementDetails = false);
    }
  }

  Future<void> _ouvrirScanner() async {
    final codeBarres = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const EcranScannerCodeBarres()),
    );

    if (!mounted || codeBarres == null) return;
    setState(() {
      _codeBarresController.text = codeBarres;
      _erreurCodeBarres = null;
      _erreur = null;
    });
    _quantiteFocusNode.requestFocus();
  }

  Future<void> _choisirDate({required bool dlc}) async {
    final date = await showDatePicker(
      context: context,
      initialDate: (dlc ? _dlc : _dlv) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;

    setState(() {
      if (dlc) {
        _dlc = date;
      } else {
        _dlv = date;
      }
      _erreurDates = null;
    });
  }

  bool _valider() {
    final quantite = int.tryParse(_quantiteController.text.trim());
    final pieces = int.tryParse(_piecesController.text.trim());
    final erreurPieces = _boiteIncomplete && (pieces == null || pieces <= 0)
        ? 'Indiquez le nombre de pièces de la boîte incomplète.'
        : null;
    // Réception comme inventaire : le lot (DLC + DLV) est obligatoire.
    String? erreurDates;
    if (_dlv == null || _dlc == null) {
      erreurDates = 'Renseignez la DLV et la DLC.';
    } else if (_dlv!.isAfter(_dlc!)) {
      erreurDates = 'La DLV ne peut pas dépasser la DLC.';
    }

    setState(() {
      _erreurCodeBarres = _codeBarresController.text.trim().isEmpty
          ? 'Scannez ou saisissez un code-barres.'
          : null;
      _erreurDates = erreurDates;
      _erreurQuantite = quantite == null || quantite <= 0
          ? 'Saisissez une quantité strictement positive.'
          : null;
      _erreurPieces = erreurPieces;
    });

    return _erreurCodeBarres == null &&
        _erreurDates == null &&
        _erreurQuantite == null &&
        _erreurPieces == null;
  }

  Future<void> _ajouterProduit() async {
    if (_estInventaire && widget.emplacementId == null) {
      setState(() => _erreur = 'Aucun emplacement n’a été sélectionné.');
      return;
    }
    if (!_valider()) return;

    setState(() {
      _enregistrementEnCours = true;
      _erreur = null;
    });

    try {
      if (_estInventaire) {
        await _scanService.enregistrerScanInventaire(
          journalId: widget.journalId,
          emplacementId: widget.emplacementId!,
          codeBarres: _codeBarresController.text.trim(),
          quantiteConditionnement: int.parse(_quantiteController.text.trim()),
          quantitePieces: _boiteIncomplete
              ? int.parse(_piecesController.text.trim())
              : null,
          dlc: _formaterIso(_dlc!),
          dlv: _formaterIso(_dlv!),
        );

        if (!mounted) return;
        Navigator.pop(context, true);
        return;
      }

      final detail = await _scanService.enregistrerScan(
        journalId: widget.journalId,
        codeBarres: _codeBarresController.text.trim(),
        quantiteConditionnement: int.parse(_quantiteController.text.trim()),
        quantitePieces: _boiteIncomplete
            ? int.parse(_piecesController.text.trim())
            : null,
        dlc: _formaterIso(_dlc!),
        dlv: _formaterIso(_dlv!),
      );

      if (!mounted) return;
      setState(() {
        _dernierDetail = detail;
        // Le produit ajouté remonte en tête de liste.
        _details = [
          detail,
          ..._details.where((element) => element.id != detail.id),
        ];
        _codeBarresController.clear();
        _quantiteController.clear();
        _piecesController.clear();
        _boiteIncomplete = false;
        _erreurPieces = null;
        _dlc = null;
        _dlv = null;
      });
    } on ScanException catch (erreur) {
      if (mounted) setState(() => _erreur = erreur.message);
    } catch (_) {
      if (mounted) {
        setState(() => _erreur = 'Impossible de joindre le serveur.');
      }
    } finally {
      if (mounted) setState(() => _enregistrementEnCours = false);
    }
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
            style: FilledButton.styleFrom(backgroundColor: Habibo.bleu),
            child: const Text('Terminer'),
          ),
        ],
      ),
    );

    if (confirmation != true || !mounted) return;
    setState(() {
      _enregistrementEnCours = true;
      _erreur = null;
    });

    try {
      await _scanService.terminerParticipation(journalId: widget.journalId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Votre participation est terminée.')),
      );
      Navigator.pop(context);
    } on ScanException catch (erreur) {
      if (mounted) setState(() => _erreur = erreur.message);
    } catch (_) {
      if (mounted) {
        setState(() => _erreur = 'Impossible de joindre le serveur.');
      }
    } finally {
      if (mounted) setState(() => _enregistrementEnCours = false);
    }
  }

  String _formaterIso(DateTime date) {
    final mois = date.month.toString().padLeft(2, '0');
    final jour = date.day.toString().padLeft(2, '0');
    return '${date.year}-$mois-$jour';
  }

  String _formaterFr(DateTime date) {
    final mois = date.month.toString().padLeft(2, '0');
    final jour = date.day.toString().padLeft(2, '0');
    return '$jour/$mois/${date.year}';
  }

  /// "2027-03-29" devient "29/03/2027" ; toute autre forme est laissée telle quelle.
  String _isoVersFr(String iso) {
    final morceaux = iso.split('-');
    if (morceaux.length != 3) return iso;
    return '${morceaux[2]}/${morceaux[1]}/${morceaux[0]}';
  }

  // ------------------------------------------------------------------
  // Affichage : réception et comptage partagent la même page
  // (en-tête blanc, panneau bleu « FORMULAIRE »).
  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return PageFormulaireScan(
      barreNavigation: BarreNavigation(
        actif: OngletNavigation.commandes,
        onSelection: (_) {},
      ),
      entete: _estInventaire
          ? EnteteFormulaireScan(
              titre: 'COMPTAGE',
              sousTitre: widget.referenceJournal,
              bloc: BlocEmplacementScan(
                nomEmplacement: widget.nomEmplacement ?? '--',
                article: widget.nomArticleAttendu ?? 'Vide pour l’instant',
                lignes: [
                  '${widget.nomRack ?? ''} · Niveau ${widget.numeroEtage ?? '-'}',
                  if (widget.quantiteStockAttendue != null)
                    'Stock attendu : ${widget.quantiteStockAttendue} pièces',
                ],
              ),
            )
          : EnteteFormulaireScan(
              titre: 'RÉCEPTION',
              sousTitre: widget.referenceJournal,
              action: _boutonTerminer(),
            ),
      panneau: _panneau,
    );
  }

  Widget _panneau(double bas) {
    return PanneauFormulaireScan(
      bas: bas,
      children: [
        const EtiquetteScan('Scannez ou saisissez le code'),
        ChampCodeScan(
          controller: _codeBarresController,
          enabled: !_enregistrementEnCours,
          erreur: _erreurCodeBarres != null,
          onScanner: _ouvrirScanner,
          onChanged: (_) {
            if (_erreurCodeBarres != null) {
              setState(() => _erreurCodeBarres = null);
            }
          },
          onSubmitted: (_) => _quantiteFocusNode.requestFocus(),
        ),
        TexteErreurScan(_erreurCodeBarres),
        const SizedBox(height: 22),
        EtiquetteScan(_estInventaire ? 'Lot compté' : 'Lot reçu'),
        if (_estInventaire && _lots.isNotEmpty) ...[
          _lotsInventaire(),
          const SizedBox(height: 12),
        ],
        ChampsLotScan(
          dlv: _dlv,
          dlc: _dlc,
          erreur: _erreurDates != null,
          onDlv: _enregistrementEnCours ? null : () => _choisirDate(dlc: false),
          onDlc: _enregistrementEnCours ? null : () => _choisirDate(dlc: true),
        ),
        TexteErreurScan(_erreurDates),
        const SizedBox(height: 22),
        const EtiquetteScan('Quantité'),
        ChampQuantiteScan(
          controller: _quantiteController,
          focusNode: _quantiteFocusNode,
          enabled: !_enregistrementEnCours,
          erreur: _erreurQuantite != null,
          onChanged: () => setState(() => _erreurQuantite = null),
          onSubmitted: _ajouterProduit,
        ),
        TexteErreurScan(_erreurQuantite),
        const SizedBox(height: 14),
        _tuileBoiteIncomplete(),
        if (_erreur != null) ...[
          const SizedBox(height: 16),
          MessageScan(
            _erreur!,
            icone: LucideIcons.circleAlert,
            couleur: Habibo.rouge,
            fond: Habibo.rougeDoux,
          ),
        ],
        if (!_estInventaire && _dernierDetail != null) ...[
          const SizedBox(height: 16),
          MessageScan(
            '${_dernierDetail!.nomArticle} ajouté · total '
            '${_dernierDetail!.quantite}',
            icone: LucideIcons.circleCheck,
            couleur: Habibo.vert,
            fond: Habibo.vertDoux,
          ),
        ],
        const SizedBox(height: 28),
        BoutonValiderScan(
          enCours: _enregistrementEnCours,
          onPressed: _ajouterProduit,
          libelle: _estInventaire ? 'Valider' : 'Ajouter',
        ),
        if (!_estInventaire) ...[
          const SizedBox(height: 36),
          _produitsDuJournal(),
        ],
      ],
    );
  }

  /// Les lots attendus dans l'emplacement : un toucher remplit la DLC et la DLV.
  Widget _lotsInventaire() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final lot in _lots)
          _pastilleLot(
            lot,
            choisi: _memeJour(_dlc, lot.dlc) && _memeJour(_dlv, lot.dlv),
          ),
      ],
    );
  }

  Widget _pastilleLot(LotEmplacement lot, {required bool choisi}) {
    return Material(
      color: choisi ? Habibo.bleu : Colors.white,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: _enregistrementEnCours ? null : () => _choisirLot(lot),
        child: ConstrainedBox(
          // Zone tactile d'au moins 48 dp, utilisable avec des gants.
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lot.nomArticle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: choisi ? Colors.white : Habibo.texte,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'DLC ${_formaterFr(lot.dlc)}',
                  style: TextStyle(
                    color: choisi ? Colors.white : Habibo.texteSecondaire,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Interrupteur « boîte incomplète » ; le nombre de pièces apparaît s'il est actif.
  Widget _tuileBoiteIncomplete() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Boîte incomplète',
                  style: TextStyle(color: Habibo.texte, fontSize: 14),
                ),
              ),
              Switch(
                value: _boiteIncomplete,
                activeTrackColor: Habibo.bleu,
                onChanged: _enregistrementEnCours
                    ? null
                    : (valeur) => setState(() {
                        _boiteIncomplete = valeur;
                        _erreurPieces = null;
                        if (!valeur) _piecesController.clear();
                      }),
              ),
            ],
          ),
        ),
        if (_boiteIncomplete) ...[
          const SizedBox(height: 14),
          EtiquetteScan(
            _estInventaire
                ? 'Pièces réelles (total compté)'
                : 'Pièces réelles (total reçu)',
          ),
          TextField(
            controller: _piecesController,
            enabled: !_enregistrementEnCours,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() => _erreurPieces = null),
            style: const TextStyle(color: Habibo.texte, fontSize: 15),
            decoration: decorationChampScan(
              hint: 'Ex. 25',
              erreur: _erreurPieces != null,
            ),
          ),
          TexteErreurScan(_erreurPieces),
        ],
      ],
    );
  }

  /// « Terminer » : l'opérateur a fini sa partie de la réception.
  Widget _boutonTerminer() {
    return TextButton.icon(
      onPressed: _enregistrementEnCours ? null : _terminerParticipation,
      style: TextButton.styleFrom(
        foregroundColor: Habibo.bleu,
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      icon: const Icon(LucideIcons.check, size: 18),
      label: const Text('TERMINER'),
    );
  }

  /// Les produits déjà reçus dans ce journal, comme des cartes de journal.
  Widget _produitsDuJournal() {
    final nombre = _details.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'DANS CE JOURNAL',
                style: TextStyle(
                  color: Habibo.texte,
                  fontSize: 18,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
            Text(
              '$nombre produit${nombre > 1 ? 's' : ''}',
              style: const TextStyle(color: Habibo.texte, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_chargementDetails && _details.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator(color: Habibo.bleu)),
          )
        else if (_erreurDetails != null && _details.isEmpty)
          Text(
            _erreurDetails!,
            style: const TextStyle(color: Habibo.rouge, fontSize: 14),
          )
        else if (_details.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'Aucun produit pour le moment. Scannez le premier.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Habibo.texteSecondaire, fontSize: 14),
            ),
          )
        else
          for (var i = 0; i < _details.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _ligneProduit(_details[i]),
          ],
      ],
    );
  }

  Widget _ligneProduit(DetailJournal detail) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: Habibo.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  detail.nomArticle.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Habibo.texte,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '× ${detail.quantite}',
                style: const TextStyle(
                  color: Habibo.texte,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                LucideIcons.arrowDownLeft,
                size: 18,
                color: Habibo.vert,
              ),
              const Spacer(),
              if (detail.dlc != null)
                Text(
                  'DLC ${_isoVersFr(detail.dlc!)}',
                  style: const TextStyle(
                    color: Habibo.texteSecondaire,
                    fontSize: 12,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
