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

# --- Boss ----------------------------------------------------------------
## Humor do Boss mudou (sleeping, curious, satisfied, impatient, furious, revelation)
signal boss_mood_changed(mood: String, previous: String)
## Exigência do Boss começou / terminou
signal boss_demand_started(id: String, text: String, seconds: float)
signal boss_demand_finished(id: String, success: bool)

# --- Efeitos temporários -------------------------------------------------
## Pede um multiplicador temporário nos pontos ganhos (o GameState aplica)
signal points_boost_requested(multiplier: float, seconds: float)
## Multiplicador atual (1.0 = nenhum) e quanto tempo falta
signal points_boost_changed(multiplier: float, seconds: float)
## Pede para travar a barra principal por um tempo (a barra decide como)
signal main_bar_lock_requested(seconds: float)

# --- Processos -----------------------------------------------------------
## Um processo (barra automática) parou por falta de cuidado (halted) ou voltou
signal process_state_changed(key: String, effect: String, halted: bool)
## Estabilidade baixa: aviso antes de parar
signal process_unstable(key: String)

# --- Programas -----------------------------------------------------------
## Um programa da área de trabalho foi aberto (id = nome da janela, ex.: WinRecycleBin)
signal program_opened(program_id: String)
## Um arquivo da Lixeira foi aberto
signal lore_file_opened(file_name: String)

# --- Kernel (prestígio profundo) ------------------------------------------
## O universo foi formatado; gain = /kernel/patches ganhos
signal universe_formatted(gain: int)
## Mudou o saldo ou um upgrade do kernel
signal kernel_changed

# Idioma (Language)
signal language_changed(locale: String)
