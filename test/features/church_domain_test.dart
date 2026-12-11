import 'package:agoge/features/church/domain/bible_plan.dart';
import 'package:agoge/features/church/domain/liturgical_calendar.dart';
import 'package:agoge/features/church/domain/prayers.dart';
import 'package:agoge/features/church/domain/saints.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Páscoa e Advento', () {
    test('datas conhecidas da Páscoa', () {
      expect(easterSunday(2024), DateTime.utc(2024, 3, 31));
      expect(easterSunday(2025), DateTime.utc(2025, 4, 20));
      expect(easterSunday(2026), DateTime.utc(2026, 4, 5));
      expect(easterSunday(2027), DateTime.utc(2027, 3, 28));
    });

    test('1º Domingo do Advento', () {
      expect(adventStart(2024), DateTime.utc(2024, 12, 1));
      expect(adventStart(2025), DateTime.utc(2025, 11, 30));
      expect(adventStart(2026), DateTime.utc(2026, 11, 29));
      expect(adventStart(2022), DateTime.utc(2022, 11, 27)); // Natal em domingo
    });
  });

  group('liturgicalDay', () {
    test('Quarta-feira de Cinzas: roxo, jejum e abstinência', () {
      final d = liturgicalDay(DateTime(2026, 2, 18));
      expect(d.title, 'Quarta-feira de Cinzas');
      expect(d.season, LiturgicalSeason.lent);
      expect(d.color, LiturgicalColor.roxo);
      expect(d.fasting, isTrue);
      expect(d.abstinence, isTrue);
    });

    test('Sexta-feira da Paixão: vermelho, jejum', () {
      final d = liturgicalDay(DateTime(2026, 4, 3));
      expect(d.season, LiturgicalSeason.triduum);
      expect(d.color, LiturgicalColor.vermelho);
      expect(d.fasting, isTrue);
    });

    test('sexta da Quaresma tem abstinência, mas não jejum', () {
      final d = liturgicalDay(DateTime(2026, 2, 27));
      expect(d.abstinence, isTrue);
      expect(d.fasting, isFalse);
    });

    test('sexta no Tempo Comum não tem abstinência obrigatória', () {
      expect(liturgicalDay(DateTime(2026, 6, 19)).abstinence, isFalse);
    });

    test('Domingo de Ramos e Páscoa', () {
      expect(liturgicalDay(DateTime(2026, 3, 29)).title, 'Domingo de Ramos');
      expect(liturgicalDay(DateTime(2026, 3, 29)).color, LiturgicalColor.vermelho);
      final e = liturgicalDay(DateTime(2026, 4, 5));
      expect(e.title, 'Domingo da Páscoa');
      expect(e.color, LiturgicalColor.branco);
      expect(e.precept, isTrue);
    });

    test('Pentecostes é vermelho; fim do Tempo Pascal', () {
      final p = liturgicalDay(DateTime(2026, 5, 24));
      expect(p.title, 'Domingo de Pentecostes');
      expect(p.color, LiturgicalColor.vermelho);
      expect(liturgicalDay(DateTime(2026, 5, 25)).season, LiturgicalSeason.ordinary);
    });

    test('Advento: semana, domingo Gaudete rosa', () {
      final d = liturgicalDay(DateTime(2026, 12, 9));
      expect(d.title, 'Quarta-feira da 2ª semana do Advento');
      expect(d.color, LiturgicalColor.roxo);
      final g = liturgicalDay(DateTime(2026, 12, 13));
      expect(g.title, '3º Domingo do Advento');
      expect(g.color, LiturgicalColor.rosa);
    });

    test('Natal e Batismo do Senhor', () {
      expect(liturgicalDay(DateTime(2026, 12, 25)).title, 'Natal do Senhor');
      expect(liturgicalDay(DateTime(2026, 12, 25)).precept, isTrue);
      expect(liturgicalDay(DateTime(2027, 1, 10)).title, 'Batismo do Senhor');
      expect(liturgicalDay(DateTime(2027, 1, 11)).season, LiturgicalSeason.ordinary);
    });

    test('semanas do Tempo Comum antes da Quaresma e depois de Pentecostes', () {
      expect(liturgicalDay(DateTime(2026, 6, 15)).title, 'Segunda-feira da 11ª semana do Tempo Comum');
      expect(liturgicalDay(DateTime(2026, 1, 14)).title, 'Quarta-feira da 1ª semana do Tempo Comum');
      expect(liturgicalDay(DateTime(2026, 11, 22)).title, 'Nosso Senhor Jesus Cristo, Rei do Universo');
    });

    test('ciclos A/B/C e I/II', () {
      // Ano litúrgico que começou no Advento de 2025 = A; 2026 = B; 2027 = C.
      expect(liturgicalDay(DateTime(2026, 6, 15)).sundayCycle, 'A');
      expect(liturgicalDay(DateTime(2026, 12, 9)).sundayCycle, 'B');
      expect(liturgicalDay(DateTime(2027, 12, 9)).sundayCycle, 'C');
      expect(liturgicalDay(DateTime(2026, 6, 15)).weekdayCycle, 'II'); // 2026 é par
      expect(liturgicalDay(DateTime(2026, 12, 9)).weekdayCycle, 'I'); // termina em 2027
    });

    test('festa fixa sobrepõe o título no Tempo Comum', () {
      final d = liturgicalDay(DateTime(2026, 8, 15));
      expect(d.title, 'Assunção de Nossa Senhora');
      expect(d.color, LiturgicalColor.branco);
    });

    test('só considera a data (ignora a hora)', () {
      expect(liturgicalDay(DateTime(2026, 4, 5, 23, 59)).title, liturgicalDay(DateTime(2026, 4, 5)).title);
    });
  });

  group('terço', () {
    test('mistérios por dia da semana', () {
      expect(mysterySetFor(DateTime(2026, 6, 15)), MysterySet.gozosos); // seg
      expect(mysterySetFor(DateTime(2026, 6, 16)), MysterySet.dolorosos); // ter
      expect(mysterySetFor(DateTime(2026, 6, 17)), MysterySet.gloriosos); // qua
      expect(mysterySetFor(DateTime(2026, 6, 18)), MysterySet.luminosos); // qui
      expect(mysterySetFor(DateTime(2026, 6, 19)), MysterySet.dolorosos); // sex
      expect(mysterySetFor(DateTime(2026, 6, 20)), MysterySet.gozosos); // sáb
      expect(mysterySetFor(DateTime(2026, 6, 21)), MysterySet.gloriosos); // dom
    });

    test('domingo muda no Advento e na Quaresma', () {
      expect(mysterySetFor(DateTime(2026, 12, 13)), MysterySet.gozosos);
      expect(mysterySetFor(DateTime(2026, 3, 8)), MysterySet.dolorosos);
    });

    test('passos do terço: 5 dezenas de 10 Ave-Marias', () {
      final steps = rosarySteps(MysterySet.gozosos);
      expect(steps.where((s) => s.prayerId == 'ave-maria').length, 3 + 50);
      expect(steps.first.prayerId, 'sinal');
      expect(steps.last.prayerId, 'salve-rainha');
      for (final s in steps) {
        prayerById(s.prayerId); // não lança: todas as orações existem
      }
    });
  });

  group('santo do dia', () {
    test('memória conhecida', () {
      expect(saintOfDay(DateTime(2026, 10, 4)), 'São Francisco de Assis');
    });
    test('sem memória fora da lista', () {
      expect(saintOfDay(DateTime(2026, 10, 5)), isNull);
    });
    test('Quaresma deixa as memórias de lado', () {
      expect(saintOfDay(DateTime(2026, 3, 4)), isNull); // São Casimiro, em plena Quaresma
    });
  });

  group('plano dos Evangelhos', () {
    test('89 dias e capítulos sequenciais', () {
      expect(gospelPlanDays, 89);
      expect(gospelReading(0), 'Mateus 1');
      expect(gospelReading(27), 'Mateus 28');
      expect(gospelReading(28), 'Marcos 1');
      expect(gospelReading(88), 'João 21');
      expect(gospelReading(89), isNull);
      expect(gospelReading(-1), isNull);
    });
    test('índice do dia', () {
      expect(planDayIndex(DateTime(2026, 12, 1), DateTime(2026, 12, 1)), 0);
      expect(planDayIndex(DateTime(2026, 12, 1), DateTime(2026, 12, 10, 23)), 9);
    });
  });
}
