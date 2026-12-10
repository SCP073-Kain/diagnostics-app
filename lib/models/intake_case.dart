class IntakeCase {
  IntakeCase({
    this.id,
    this.complaint = '',
    this.model = '',
    this.description = '',
    String? date,
    Map<String, dynamic>? answers,
    this.confirmed = '',
    this.basis = '',
    this.platform = '',
    Map<String, String>? extra,
    this.cost = '',
    this.hours = '',
    this.timestamp,
  })  : date = date ?? _today(),
        answers = answers ?? {},
        extra = extra ?? {};

  String? id;
  String complaint;
  String model;
  String description;
  String date;
  Map<String, dynamic> answers;
  String confirmed;
  String basis;
  String platform;
  Map<String, String> extra;
  String cost;
  String hours;
  int? timestamp;

  factory IntakeCase.fromJson(Map<String, dynamic> json) => IntakeCase(
        id: json['id']?.toString(),
        complaint: json['complaint']?.toString() ?? '',
        model: json['model']?.toString() ?? '',
        description: json['desc']?.toString() ?? '',
        date: json['date']?.toString(),
        answers: Map<String, dynamic>.from(
          json['st'] as Map? ?? const {},
        ),
        confirmed: json['confirmed']?.toString() ?? '',
        basis: json['basis']?.toString() ?? '',
        platform: json['platform']?.toString() ?? '',
        extra: Map<String, String>.from(
          (json['ex'] is Map ? json['ex'] as Map : const {}).map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          ),
        ),
        cost: json['cost']?.toString() ?? '',
        hours: json['hours']?.toString() ?? '',
        timestamp: json['ts'] is num
            ? (json['ts'] as num).toInt()
            : int.tryParse('${json['ts']}'),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'complaint': complaint,
        'model': model,
        'desc': description,
        'date': date,
        'st': answers,
        'confirmed': confirmed,
        'basis': basis,
        'platform': platform,
        'ex': extra,
        'cost': cost,
        'hours': hours,
        'ts': timestamp,
      };

  static String _today() {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }
}
