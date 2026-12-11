/// Exercício do catálogo já traduzido/mapeado para o nosso modelo.
class CatalogExercise {
  const CatalogExercise({
    required this.wgerId,
    required this.name,
    required this.nameEn,
    required this.muscleGroup,
    required this.secondaryMuscles,
    required this.equipment,
    required this.instructions,
    required this.imageUrls,
  });

  final int wgerId;
  final String name;
  final String? nameEn;
  final String muscleGroup;
  final List<String> secondaryMuscles;
  final String equipment;
  final String instructions;
  final List<String> imageUrls;
}

const _langPt = 7;
const _langEn = 2;

/// Músculo wger (nome latino) -> grupo muscular do app.
const _muscleMap = {
  'Anterior deltoid': 'ombros',
  'Biceps brachii': 'biceps',
  'Brachialis': 'biceps',
  'Biceps femoris': 'posterior',
  'Gastrocnemius': 'panturrilha',
  'Soleus': 'panturrilha',
  'Gluteus maximus': 'gluteos',
  'Latissimus dorsi': 'costas',
  'Trapezius': 'costas',
  'Obliquus externus abdominis': 'abdomen',
  'Rectus abdominis': 'abdomen',
  'Pectoralis major': 'peito',
  'Serratus anterior': 'peito',
  'Quadriceps femoris': 'quadriceps',
  'Triceps brachii': 'triceps',
};

/// Categoria wger -> grupo muscular (fallback quando não há músculos).
const _categoryMap = {
  'Abs': 'abdomen',
  'Arms': 'biceps',
  'Back': 'costas',
  'Calves': 'panturrilha',
  'Chest': 'peito',
  'Legs': 'quadriceps',
  'Shoulders': 'ombros',
  'Cardio': 'cardio',
};

const _equipmentMap = {
  'Barbell': 'barra',
  'SZ-Bar': 'barra',
  'Dumbbell': 'halteres',
  'Cable machine': 'polia',
  'Kettlebell': 'kettlebell',
  'Bench': 'banco',
  'Incline bench': 'banco',
};

String _muscleOf(Map m) => _muscleMap[m['name']] ?? '';

String _equipmentOf(List equipment) {
  for (final e in equipment) {
    final mapped = _equipmentMap[(e as Map)['name']];
    if (mapped != null && mapped != 'banco') return mapped;
  }
  for (final e in equipment) {
    if (_equipmentMap[(e as Map)['name']] == 'banco') return 'banco';
  }
  return 'corpo';
}

/// Remove HTML simples das descrições do wger.
String stripHtml(String html) {
  var s = html
      .replaceAll(RegExp(r'</(li|p|ol|ul)>|<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&');
  s = s.replaceAll(RegExp(r'[ \t]+\n'), '\n').replaceAll(RegExp(r'\n{2,}'), '\n');
  return s.trim();
}

/// Converte um item de `/exerciseinfo/` em [CatalogExercise].
/// Prefere tradução pt; cai para en. Retorna null se não houver nenhuma.
CatalogExercise? mapWgerExercise(Map<String, dynamic> json) {
  final translations = (json['translations'] as List? ?? const [])
      .cast<Map<String, dynamic>>();
  Map<String, dynamic>? byLang(int lang) {
    for (final t in translations) {
      if (t['language'] == lang && (t['name'] as String? ?? '').trim().isNotEmpty) {
        return t;
      }
    }
    return null;
  }

  final pt = byLang(_langPt);
  final en = byLang(_langEn);
  final chosen = pt ?? en;
  if (chosen == null) return null;

  final muscles = (json['muscles'] as List? ?? const []).cast<Map>();
  final secondary = (json['muscles_secondary'] as List? ?? const []).cast<Map>();
  final primary = muscles.map(_muscleOf).where((m) => m.isNotEmpty);
  final category = (json['category'] as Map?)?['name'] as String?;
  final group = primary.isNotEmpty
      ? primary.first
      : (_categoryMap[category] ?? 'outro');

  final images = (json['images'] as List? ?? const []).cast<Map>().toList()
    ..sort((a, b) => (b['is_main'] == true ? 1 : 0) - (a['is_main'] == true ? 1 : 0));

  return CatalogExercise(
    wgerId: json['id'] as int,
    name: (chosen['name'] as String).trim(),
    nameEn: (en?['name'] as String?)?.trim(),
    muscleGroup: group,
    secondaryMuscles: {
      for (final m in secondary)
        if (_muscleOf(m).isNotEmpty && _muscleOf(m) != group) _muscleOf(m)
    }.toList(),
    equipment: _equipmentOf(json['equipment'] as List? ?? const []),
    instructions: stripHtml(chosen['description'] as String? ?? ''),
    imageUrls: [
      for (final i in images)
        if ((i['image'] as String?)?.isNotEmpty ?? false) i['image'] as String
    ],
  );
}
