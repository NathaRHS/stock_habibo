import 'package:flutter/material.dart';
import 'package:flutter_application/models/ligne_picking.dart';
import 'package:flutter_application/models/scan_ligne_response.dart';
import 'package:flutter_application/screens/ecran_scanner_code_barres.dart';
import 'package:flutter_application/services/picking_service.dart';
import 'package:flutter_application/theme/habibo.dart';
import 'package:flutter_application/widgets/barre_navigation.dart';
import 'package:flutter_application/widgets/formulaire_scan.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class EcranScanSortieMaquette extends StatefulWidget {
  const EcranScanSortieMaquette({
    super.key,
    required this.baseUrl,
    required this.accessToken,
    required this.ligne,
  });

  final String baseUrl;
  final String accessToken;
  final LignePicking ligne;

  @override
  State<EcranScanSortieMaquette> createState() =>
      _EcranScanSortieMaquetteState();
}

/// Prélèvement d'une ligne de picking, dans le même formulaire que le
/// comptage : code scanné, lot imposé par la ligne, quantité.
class _EcranScanSortieMaquetteState extends State<EcranScanSortieMaquette> {
  late final PickingService _service;
  final _codeController = TextEditingController();
  late final TextEditingController _quantiteController;
  final _quantiteFocusNode = FocusNode();

  String? _erreurCode;
  String? _erreurQuantite;
  String? _erreur;
  bool _enregistrement = false;

  int get _maximum => widget.ligne.quantiteConditionnementsAPrelever;

  @override
  void initState() {
    super.initState();
    _service = PickingService(
      baseUrl: widget.baseUrl,
      accessToken: widget.accessToken,
    );
    // Par défaut, on propose de prélever tout ce qui est prévu.
    _quantiteController = TextEditingController(text: '$_maximum');
  }

  @override
  void dispose() {
    _codeController.dispose();
    _quantiteController.dispose();
    _quantiteFocusNode.dispose();
    super.dispose();
  }

  Future<void> _ouvrirScanner() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const EcranScannerCodeBarres()),
    );
    if (!mounted || code == null) return;
    setState(() {
      _codeController.text = code;
      _erreurCode = null;
      _erreur = null;
    });
    _quantiteFocusNode.requestFocus();
  }

  Future<void> _confirmer() async {
    final code = _codeController.text.trim();
    final quantite = int.tryParse(_quantiteController.text.trim());

    setState(() {
      _erreur = null;
      _erreurCode = code.isEmpty ? 'Scannez d’abord le conditionnement.' : null;
      _erreurQuantite = quantite == null || quantite <= 0
          ? 'Saisissez une quantité valide.'
          : quantite > _maximum
          ? 'Maximum prévu : $_maximum pack${_maximum > 1 ? 's' : ''}.'
          : null;
    });
    if (_erreurCode != null || _erreurQuantite != null) return;

    setState(() => _enregistrement = true);
    try {
      final resultat = await _service.scannerLigne(
        lignePickingId: widget.ligne.id,
        codeBarres: code,
        quantiteConditionnement: quantite!,
        dlc: widget.ligne.dlc,
        dlv: widget.ligne.dlv,
      );
      if (mounted) Navigator.pop<ScanLigneResponse>(context, resultat);
    } catch (erreur) {
      if (!mounted) return;
      setState(
        () => _erreur = erreur.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) setState(() => _enregistrement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ligne = widget.ligne;
    final packs = ligne.quantiteConditionnementsAPrelever;

    return PageFormulaireScan(
      barreNavigation: BarreNavigation(
        actif: OngletNavigation.commandes,
        onSelection: (_) {},
      ),
      entete: EnteteFormulaireScan(
        titre: 'PRÉLÈVEMENT',
        sousTitre: 'Étape ${ligne.ordrePassage} du parcours',
        bloc: BlocEmplacementScan(
          nomEmplacement: ligne.nomEmplacement,
          article: ligne.nomArticle,
          lignes: [
            'À prélever : $packs pack${packs > 1 ? 's' : ''}',
            '${ligne.quantitePiecesAPrelever} pièces',
          ],
        ),
      ),
      panneau: (bas) => PanneauFormulaireScan(
        bas: bas,
        children: [
          const EtiquetteScan('Scannez ou saisissez le code'),
          ChampCodeScan(
            controller: _codeController,
            enabled: !_enregistrement,
            erreur: _erreurCode != null,
            onScanner: _ouvrirScanner,
            onChanged: (_) {
              if (_erreurCode != null) setState(() => _erreurCode = null);
            },
            onSubmitted: (_) => _quantiteFocusNode.requestFocus(),
          ),
          TexteErreurScan(_erreurCode),
          const SizedBox(height: 22),
          // Le lot est imposé par la ligne de picking : on le lit seulement.
          const EtiquetteScan('Lot à prélever'),
          ChampsLotScan(dlv: ligne.dlv, dlc: ligne.dlc),
          const SizedBox(height: 22),
          const EtiquetteScan('Quantité (packs)'),
          ChampQuantiteScan(
            controller: _quantiteController,
            focusNode: _quantiteFocusNode,
            enabled: !_enregistrement,
            erreur: _erreurQuantite != null,
            maximum: _maximum,
            onChanged: () => setState(() => _erreurQuantite = null),
            onSubmitted: _confirmer,
          ),
          TexteErreurScan(_erreurQuantite),
          if (_erreur != null) ...[
            const SizedBox(height: 16),
            MessageScan(
              _erreur!,
              icone: LucideIcons.circleAlert,
              couleur: Habibo.rouge,
              fond: Habibo.rougeDoux,
            ),
          ],
          const SizedBox(height: 28),
          BoutonValiderScan(enCours: _enregistrement, onPressed: _confirmer),
        ],
      ),
    );
  }
}
