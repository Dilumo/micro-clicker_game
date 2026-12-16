# event_bus.gd (autoload EventBus)
# Sinais globais do jogo. Os módulos conversam por aqui, sem referência direta entre si:
# quem emite não sabe quem escuta, e um módulo removido só deixa de escutar.
extends Node

# --- Progresso ---
## Alguma fonte (barra principal, barra automática...) gerou pontos.
signal points_earned(amount: int, source: String)
signal points_changed(points: int)
signal clicks_changed(clicks: int)
signal reset_points_changed(reset_points: int)
## Algum stat (velocidade, pontos por barra, crítico...) mudou.
signal stats_changed

# --- Upgrades e barras ---
signal upgrade_bought(upgrade_name: String, level: int)
signal reset_upgrade_bought(upgrade_name: String)
## Um efeito pediu uma barra automática nova (AutoBarData).
signal auto_bar_requested(data: Resource)

# --- Fluxo ---
signal gameplay_started
signal universe_rebooted
signal end_game_requested
## Menu Iniciar > Shut Down: o gameplay leva para a tela de reset
signal shutdown_requested
signal scene_changed(scene_path: String)

# --- Save ---
signal save_requested
signal game_saved
signal game_loaded

# --- Mensagens (LOG / terminal) ---
## type: system, info, unlock, alert, error, boss
signal notify(sender: String, message: String, type: String)
