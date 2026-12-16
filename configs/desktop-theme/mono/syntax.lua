
-- Black Silver syntax
for group, color in pairs({
  Comment='#939da9', Constant='#efc188', Number='#efc188', Boolean='#efc188',
  String='#9dd5b1', Character='#9dd5b1', Function='#96bff0', Type='#8dd3da',
  Statement='#c6a8ed', Conditional='#c6a8ed', Repeat='#c6a8ed', Keyword='#c6a8ed',
  Operator='#c6ccda', PreProc='#e8a8c6', Special='#8dd3da', Error='#f29b9b',
  Underlined='#96bff0', DiagnosticError='#f29b9b', DiagnosticWarn='#efc188',
  DiagnosticInfo='#96bff0', DiagnosticHint='#8dd3da', DiagnosticOk='#9dd5b1',
}) do
  hi(group, color, nil, { italic=group=='Comment', underline=group=='Underlined' })
end
