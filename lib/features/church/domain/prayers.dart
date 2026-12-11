import 'liturgical_calendar.dart';

/// Orações tradicionais (domínio público).
class Prayer {
  const Prayer(this.id, this.title, this.text);
  final String id;
  final String title;
  final String text;
}

const prayers = <Prayer>[
  Prayer('sinal', 'Sinal da Cruz',
      'Em nome do Pai, e do Filho, e do Espírito Santo. Amém.'),
  Prayer('credo', 'Creio (Símbolo dos Apóstolos)',
      'Creio em Deus Pai todo-poderoso, criador do céu e da terra. E em Jesus Cristo, seu único Filho, nosso Senhor, que foi concebido pelo poder do Espírito Santo, nasceu da Virgem Maria, padeceu sob Pôncio Pilatos, foi crucificado, morto e sepultado; desceu à mansão dos mortos, ressuscitou ao terceiro dia, subiu aos céus, está sentado à direita de Deus Pai todo-poderoso, donde há de vir a julgar os vivos e os mortos. Creio no Espírito Santo, na santa Igreja Católica, na comunhão dos santos, na remissão dos pecados, na ressurreição da carne, na vida eterna. Amém.'),
  Prayer('pai-nosso', 'Pai-Nosso',
      'Pai nosso que estais nos céus, santificado seja o vosso nome, venha a nós o vosso reino, seja feita a vossa vontade assim na terra como no céu. O pão nosso de cada dia nos dai hoje, perdoai-nos as nossas ofensas assim como nós perdoamos a quem nos tem ofendido, e não nos deixeis cair em tentação, mas livrai-nos do mal. Amém.'),
  Prayer('ave-maria', 'Ave-Maria',
      'Ave, Maria, cheia de graça, o Senhor é convosco, bendita sois vós entre as mulheres e bendito é o fruto do vosso ventre, Jesus. Santa Maria, Mãe de Deus, rogai por nós, pecadores, agora e na hora de nossa morte. Amém.'),
  Prayer('gloria', 'Glória ao Pai',
      'Glória ao Pai, e ao Filho, e ao Espírito Santo. Como era no princípio, agora e sempre. Amém.'),
  Prayer('fatima', 'Ó meu Jesus',
      'Ó meu Jesus, perdoai-nos, livrai-nos do fogo do inferno, levai as almas todas para o céu, principalmente as que mais precisarem.'),
  Prayer('salve-rainha', 'Salve Rainha',
      'Salve, Rainha, Mãe de misericórdia, vida, doçura e esperança nossa, salve! A vós bradamos, os degredados filhos de Eva; a vós suspiramos, gemendo e chorando neste vale de lágrimas. Eia, pois, advogada nossa, esses vossos olhos misericordiosos a nós volvei; e depois deste desterro mostrai-nos Jesus, bendito fruto do vosso ventre, ó clemente, ó piedosa, ó doce sempre Virgem Maria. Rogai por nós, santa Mãe de Deus, para que sejamos dignos das promessas de Cristo. Amém.'),
  Prayer('angelus', 'Angelus',
      'O Anjo do Senhor anunciou a Maria. E ela concebeu do Espírito Santo.\nAve-Maria...\nEis aqui a serva do Senhor. Faça-se em mim segundo a vossa palavra.\nAve-Maria...\nE o Verbo divino se fez carne. E habitou entre nós.\nAve-Maria...\nRogai por nós, santa Mãe de Deus. Para que sejamos dignos das promessas de Cristo.\nOremos: Infundi, Senhor, a vossa graça em nossos corações, para que nós, que pela anunciação do Anjo conhecemos a encarnação de Cristo, vosso Filho, cheguemos, por sua paixão e cruz, à glória da ressurreição. Por Cristo, nosso Senhor. Amém.'),
  Prayer('regina-caeli', 'Rainha do Céu (Tempo Pascal)',
      'Rainha do Céu, alegrai-vos, aleluia! Porque Aquele que merecestes trazer em vosso seio, aleluia, ressuscitou como disse, aleluia. Rogai por nós a Deus, aleluia.\nAlegrai-vos e exultai, Virgem Maria, aleluia! Porque o Senhor ressuscitou verdadeiramente, aleluia.'),
  Prayer('sao-miguel', 'São Miguel Arcanjo',
      'São Miguel Arcanjo, defendei-nos no combate, sede o nosso refúgio contra as maldades e ciladas do demônio. Ordene-lhe Deus, instantemente o pedimos; e vós, príncipe da milícia celeste, pelo poder divino, precipitai no inferno a satanás e aos outros espíritos malignos que andam pelo mundo para perdição das almas. Amém.'),
  Prayer('contricao', 'Ato de Contrição',
      'Meu Deus, porque sois tão bom, eu me arrependo de todo o coração de vos ter ofendido. Prometo, com a vossa graça, nunca mais pecar e fugir das ocasiões de pecado. Senhor, tende piedade de mim, pecador. Amém.'),
  Prayer('oferecimento', 'Oferecimento do dia',
      'Divino Coração de Jesus, eu vos ofereço, por meio do Coração Imaculado de Maria, as orações, obras e sofrimentos deste dia, em reparação dos pecados e por todas as intenções pelas quais Vos imolais continuamente no santo sacrifício do altar. Amém.'),
  Prayer('anjo-guarda', 'Anjo da Guarda',
      'Santo Anjo do Senhor, meu zeloso guardador, se a ti me confiou a piedade divina, sempre me rege, guarda, governa e ilumina. Amém.'),
  Prayer('pureza', 'Pedido de pureza',
      'Senhor Jesus, Coração puro e manso, guardai o meu coração e os meus olhos. Dai-me a graça de amar com liberdade e de escolher o bem. Mãe Santíssima, cobri-me com o vosso manto. Amém.'),
];

Prayer prayerById(String id) => prayers.firstWhere((p) => p.id == id);

/// Um mistério do terço.
class Mystery {
  const Mystery(this.title, this.fruit);
  final String title;
  final String fruit;
}

const mysteries = <MysterySet, List<Mystery>>{
  MysterySet.gozosos: [
    Mystery('A Anunciação do Anjo a Maria', 'Humildade'),
    Mystery('A Visitação de Maria a Isabel', 'Caridade fraterna'),
    Mystery('O Nascimento de Jesus em Belém', 'Desapego'),
    Mystery('A Apresentação de Jesus no Templo', 'Obediência'),
    Mystery('O Encontro do Menino Jesus no Templo', 'Busca de Jesus'),
  ],
  MysterySet.luminosos: [
    Mystery('O Batismo de Jesus no Jordão', 'Abertura ao Espírito Santo'),
    Mystery('As Bodas de Caná', 'Confiança em Maria'),
    Mystery('O Anúncio do Reino e o convite à conversão', 'Conversão'),
    Mystery('A Transfiguração do Senhor', 'Desejo de santidade'),
    Mystery('A Instituição da Eucaristia', 'Amor à Eucaristia'),
  ],
  MysterySet.dolorosos: [
    Mystery('A Agonia de Jesus no Horto', 'Arrependimento dos pecados'),
    Mystery('A Flagelação do Senhor', 'Pureza'),
    Mystery('A Coroação de espinhos', 'Coragem'),
    Mystery('Jesus carrega a Cruz', 'Paciência'),
    Mystery('A Crucifixão e morte de Jesus', 'Perdão e salvação das almas'),
  ],
  MysterySet.gloriosos: [
    Mystery('A Ressurreição de Jesus', 'Fé'),
    Mystery('A Ascensão de Jesus ao Céu', 'Esperança'),
    Mystery('A Vinda do Espírito Santo', 'Amor a Deus'),
    Mystery('A Assunção de Maria', 'Graça de uma boa morte'),
    Mystery('A Coroação de Maria no Céu', 'Devoção a Maria'),
  ],
};

/// Passos do terço guiado: o texto de cada etapa e a oração a rezar.
class RosaryStep {
  const RosaryStep(this.title, this.prayerId, {this.meditation, this.counter});
  final String title;
  final String prayerId;
  final String? meditation;

  /// "3 de 10" nas Ave-Marias da dezena.
  final String? counter;
}

List<RosaryStep> rosarySteps(MysterySet set) {
  final steps = <RosaryStep>[
    const RosaryStep('Sinal da Cruz', 'sinal'),
    const RosaryStep('Creio', 'credo'),
    const RosaryStep('Pai-Nosso', 'pai-nosso'),
    for (var i = 1; i <= 3; i++) RosaryStep('Ave-Maria ($i de 3)', 'ave-maria'),
    const RosaryStep('Glória', 'gloria'),
  ];
  final list = mysteries[set]!;
  for (var i = 0; i < list.length; i++) {
    final m = list[i];
    final head = '${i + 1}º mistério';
    steps.add(RosaryStep(head, 'pai-nosso', meditation: '${m.title}\nFruto: ${m.fruit}'));
    for (var n = 1; n <= 10; n++) {
      steps.add(RosaryStep('$head · Ave-Maria $n de 10', 'ave-maria', meditation: m.title));
    }
    steps.add(RosaryStep('$head · Glória', 'gloria', meditation: m.title));
    steps.add(RosaryStep('$head · Ó meu Jesus', 'fatima', meditation: m.title));
  }
  steps.add(const RosaryStep('Salve Rainha', 'salve-rainha'));
  return steps;
}

/// Perguntas do exame de consciência (decálogo, de forma breve).
const examenQuestions = <String>[
  'Amei a Deus sobre todas as coisas? Rezei e busquei a Ele?',
  'Usei o nome de Deus com respeito?',
  'Participei da Missa aos domingos e dias de preceito?',
  'Honrei meus pais e cumpri meus deveres?',
  'Guardei o coração e os olhos? Fui casto em pensamentos e atos?',
  'Fui honesto no trabalho e com os bens dos outros?',
  'Disse a verdade? Falei mal de alguém?',
  'Tive inveja, ira ou rancor? Perdoei?',
  'Cumpri meus compromissos e cuidei de quem depende de mim?',
];
