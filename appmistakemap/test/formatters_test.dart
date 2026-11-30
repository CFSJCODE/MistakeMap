import 'package:appmistakemap/theme/formatters.dart';
import 'package:flutter_test/flutter_test.dart';

/// Leitor de CSV só para o teste, no formato que uma planilha usa: campos
/// separados por ponto e vírgula, aspas duplicadas dentro de campo entre
/// aspas e fim de registro em LF, CR sozinho ou CRLF.
List<List<String>> _lerCsv(String texto) {
  final registros = <List<String>>[];
  var campos = <String>[];
  final campo = StringBuffer();
  var entreAspas = false;
  for (var i = 0; i < texto.length; i++) {
    final c = texto[i];
    if (entreAspas) {
      if (c != '"') {
        campo.write(c);
      } else if (i + 1 < texto.length && texto[i + 1] == '"') {
        campo.write('"');
        i++;
      } else {
        entreAspas = false;
      }
    } else if (c == '"') {
      entreAspas = true;
    } else if (c == ';') {
      campos.add(campo.toString());
      campo.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < texto.length && texto[i + 1] == '\n') i++;
      campos.add(campo.toString());
      campo.clear();
      registros.add(campos);
      campos = <String>[];
    } else {
      campo.write(c);
    }
  }
  campos.add(campo.toString());
  registros.add(campos);
  return registros;
}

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
      expect(csvCell('\t=1+1'), "'\t=1+1");
      expect(csvCell('Ana'), 'Ana');
    });

    test('neutraliza fórmula depois de espaços, como o servidor', () {
      expect(csvCell(' =1+1'), "' =1+1");
      expect(csvCell('  @soma'), "'  @soma");
      expect(csvCell(' -1'), "' -1");
      // Sinal no meio do texto não é fórmula.
      expect(csvCell('Ana = Silva'), 'Ana = Silva');
      expect(csvCell('a@b.dev'), 'a@b.dev');
      expect(csvCell('2º ano - A'), '2º ano - A');
    });

    test('protege ponto e vírgula, aspas e quebra de linha', () {
      expect(csvCell('Ana; Silva'), '"Ana; Silva"');
      expect(csvCell('Ana "Nina" Silva'), '"Ana ""Nina"" Silva"');
      expect(csvCell('Ana\nSilva'), '"Ana\nSilva"');
      expect(csvCell('Ana\rSilva'), '"Ana\rSilva"');
      expect(csvCell('Ana\r\nSilva'), '"Ana\r\nSilva"');
      // Retorno de carro no começo: vira texto e fica entre aspas.
      expect(csvCell('\rAna'), '"\'\rAna"');
    });

    test('uma planilha lê cada valor de volta numa só célula', () {
      const valores = [
        'Ana',
        '',
        'Ana; Silva',
        'Ana "Nina" Silva',
        '"',
        'Ana\nSilva',
        'Ana\rSilva',
        'Ana\r\nSilva',
        'Ana\n',
        'a;b"c\rd\ne',
        'São João, 2º ano',
      ];
      for (final valor in valores) {
        final csv = [
          ['email', 'nome', 'papel'].map(csvCell).join(';'),
          ['a@b.dev', valor, 'Estudante'].map(csvCell).join(';'),
        ].join('\n');
        expect(_lerCsv(csv), [
          ['email', 'nome', 'papel'],
          ['a@b.dev', valor, 'Estudante'],
        ], reason: 'valor: ${valor.codeUnits}');
      }
    });

    test('fórmula com quebra de linha continua numa só célula', () {
      final csv = ['a@b.dev', '=1+1\r2', 'x'].map(csvCell).join(';');
      expect(_lerCsv(csv), [
        ['a@b.dev', "'=1+1\r2", 'x'],
      ]);
    });
  });
}
