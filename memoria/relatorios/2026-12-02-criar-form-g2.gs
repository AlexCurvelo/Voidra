/**
 * Cria o formulário "Validação Visual Humana + Playtest G2 — Voidra"
 * Como usar:
 * 1. Abra https://script.google.com/ e crie um projeto novo.
 * 2. Cole este código no editor, substituindo o conteúdo.
 * 3. Execute a função criarFormularioG2().
 * 4. Autorize quando solicitado.
 * 5. Veja o URL do formulário no log (View > Logs).
 */
function criarFormularioG2() {
  var form = FormApp.create('Validação Visual Humana + Playtest G2 — Voidra');
  form.setDescription('Preencha após jogar o Voidra (branch hybrid-flight). Avalie validação visual e se o jogo foi divertido por 2 minutos (G2).');

  // Seção 1 — Identificação
  form.addSectionHeaderItem().setTitle('Identificação');
  form.addTextItem().setTitle('Nome (opcional)');
  form.addTextItem().setTitle('Data').setHelpText('Ex.: 02/12/2026');
  form.addTextItem().setTitle('Duração do teste');
  form.addMultipleChoiceItem().setTitle('Modo').setChoiceValues(['Editor', 'Build']).setRequired(true);

  // Seção 2 — Validação Visual
  form.addPageBreakItem().setTitle('Validação Visual');
  var visuais = [
    '1) Fake × letal: fakes parecem claramente não-ameaça (mais escuros/azulados/semitransparentes) e letais mais sólidos/claros?',
    '2) Gradiente no radar: asteroides transitam gradualmente azul (fake/distante) → vermelho (letal/próximo do perímetro)?',
    '3) Spread: asteroides aparecem espalhados pela área visível, sem coluna fixa 3x3?',
    '4) Splits: ao quebrar, asteroide divide em pedaços menores visíveis (tier inferior/debris), sem sumir estranho?',
    '5) DANGER no HUD: valor DANGER 000–100 aparece e muda de forma compreensível durante a corrida?',
    '6) Meteoros: surgem/avisam/trajetória e rastro fazem sentido; não parecem asteroide comum?',
    '7) Spawners: fluxo de asteroides/meteoros parece contínuo, sem “buracos” longos ou surgimento em massa estranho?',
    '8) Nave fighter03: modelo/material/orientação/câmera ok no jogo (sem visual quebrado)?'
  ];
  visuais.forEach(function(q) {
    form.addMultipleChoiceItem().setTitle(q).setChoiceValues(['OK', 'Não OK']).setRequired(true);
    form.addParagraphTextItem().setTitle('Observações — ' + q.substring(0, 50) + '...');
  });

  // Seção 3 — Playtest G2
  form.addPageBreakItem().setTitle('Playtest G2 — divertido por 2 minutos?');
  var escala = ['1 - Não', '2', '3', '4', '5 - Muito'];
  [
    'Entendi rápido o que fazer',
    'Controles responsivos e justos',
    'Dificuldade/ritmo engajou por 2 min',
    'Perigos legíveis',
    'Quis jogar de novo'
  ].forEach(function(q) {
    form.addScaleItem().setTitle(q).setBounds(1, 5).setLabels('Não', 'Muito').setRequired(true);
  });
  form.addMultipleChoiceItem().setTitle('Veredito G2: foi divertido por 2 minutos?').setChoiceValues(['Sim', 'Não']).setRequired(true);
  form.addParagraphTextItem().setTitle('Comentários do veredito G2');

  // Seção 4 — Problemas e sugestões
  form.addPageBreakItem().setTitle('Problemas e sugestões');
  form.addParagraphTextItem().setTitle('Bugs/erros visuais');
  form.addParagraphTextItem().setTitle('Confusão de gameplay');
  form.addParagraphTextItem().setTitle('Performance percebida');
  form.addParagraphTextItem().setTitle('Sugestão principal');

  Logger.log('Form criado: ' + form.getEditUrl());
  Logger.log('Form público: ' + form.getPublishedUrl());
}
