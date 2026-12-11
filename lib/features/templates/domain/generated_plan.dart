class GeneratedExercise {
  const GeneratedExercise({
    required this.exerciseId,
    required this.name,
    required this.muscleGroup,
    required this.sets,
    required this.repsMin,
    required this.repsMax,
    required this.restSeconds,
  });

  final String exerciseId, name, muscleGroup;
  final int sets, repsMin, repsMax, restSeconds;
}

class GeneratedDay {
  const GeneratedDay({required this.name, required this.exercises});
  final String name;
  final List<GeneratedExercise> exercises;
}

class GeneratedPlan {
  const GeneratedPlan({
    required this.name,
    required this.description,
    required this.days,
  });
  final String name, description;
  final List<GeneratedDay> days;
}
