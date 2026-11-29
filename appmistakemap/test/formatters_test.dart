import 'package:appmistakemap/theme/formatters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatThousands', () {
    test('separa milhares com ponto', () {
      expect(formatThousands(19156), '19.156');
      expect(formatThousands(999), '999');
      expect(formatThousands(1000000), '1.000.000');
    });

    test('arredonda num e preserva o sinal negativo', () {
      expect(formatThousands(-12345), '-12.345');
      expect(formatThousands(1234.6), '1.235');
      expect(formatThousands(0), '0');
    });
  });

  group('csvCell', () {
    test('neutraliza fórmula vinda do cadastro', () {
      expect(csvCell('=HYPERLINK("x")'), '"\'=HYPERLINK(""x"")"');
      expect(csvCell('+5511'), "'+5511");
      expect(csvCell('-1'), "'-1");
      expect(csvCell('@soma'), "'@soma");
      expect(csvCell('Ana'), 'Ana');
    });

    test('protege ponto e vírgula, aspas e quebra de linha', () {
      expect(csvCell('Ana; Silva'), '"Ana; Silva"');
      expect(csvCell('Ana "Nina" Silva'), '"Ana ""Nina"" Silva"');
      expect(csvCell('Ana\nSilva'), '"Ana\nSilva"');
    });
  });
}
