std = 'lua54'
max_line_length = 120
globals = {
  'wezterm',
}

files['tests/'] = {
  std = '+busted',
  max_line_length = false,
}
