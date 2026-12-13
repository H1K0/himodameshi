/**
 * Глобальное хранилище (Store) приложения.
 * Содержит реактивные данные, доступные на всех страницах.
 */

import { browser } from '$app/environment';

// Загружаем сохраненный профиль из localStorage (только в браузере)
const savedProfile = browser ? localStorage.getItem('himo_profile') : null;

/**
 * Профиль текущего пользователя.
 * Если сохраненного профиля нет, создаем пустой.
 */
export const userProfile = $state(
  savedProfile ? JSON.parse(savedProfile) : {
    username: '',           // Логин с сервера
    isTelegramLinked: false // Статус привязки Telegram
  }
);

/**
 * Массив команд (пока не используется, так как команды грузятся с API).
 */
export const teamsData = $state([]);

// Автоматически сохраняем профиль в localStorage при его изменении
if (browser) {
  $effect.root(() => {
    $effect(() => {
      localStorage.setItem('himo_profile', JSON.stringify(userProfile));
    });
  });
}