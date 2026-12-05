/// Une consigne de rangement : poser tel article, sur tel emplacement,
/// en telle quantité. [dateRangement] est vide tant que ce n'est pas posé.
class LigneRangement {
  const LigneRangement({
    required this.mouvementId,
    required this.nomArticle,
    required this.nomEmplacement,
    required this.nomRack,
    required this.numeroEtage,
    required this.nombreConditionnements,
    required this.quantitePieces,
    this.nomConditionnement,
    this.dlc,
    this.dlv,
    this.dateRangement,
    this.rangeur,
  });

  final int mouvementId;
  final String nomArticle;
  final String nomEmplacement;
  final String nomRack;
  final int numeroEtage;
  final int nombreConditionnements;
  final int quantitePieces;
  final String? nomConditionnement;
  final DateTime? dlc;
  final DateTime? dlv;
  final DateTime? dateRangement;
  final String? rangeur;

  bool get estPosee => dateRangement != null;

  factory LigneRangement.fromJson(Map<String, dynamic> json) {
    DateTime? date(String cle) {
      final valeur = json[cle];
      return valeur is String ? DateTime.tryParse(valeur) : null;
    }

    return LigneRangement(
      mouvementId: (json['mouvementId'] as num).toInt(),
      nomArticle: json['nomArticle'] as String? ?? '',
      nomEmplacement: json['nomEmplacement'] as String? ?? '',
      nomRack: json['nomRack'] as String? ?? '',
      numeroEtage: (json['numeroEtage'] as num?)?.toInt() ?? 0,
      nombreConditionnements:
          (json['nombreConditionnements'] as num?)?.toInt() ?? 0,
      quantitePieces: (json['quantitePieces'] as num?)?.toInt() ?? 0,
      nomConditionnement: json['nomConditionnement'] as String?,
      dlc: date('dlc'),
      dlv: date('dlv'),
      dateRangement: date('dateRangement'),
      rangeur: json['rangeur'] as String?,
    );
  }
}
