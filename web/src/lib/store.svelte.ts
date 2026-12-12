import { browser } from '$app/environment';

// Загружаем профиль (только логин и статус Telegram)
const savedProfile = browser ? localStorage.getItem('himo_profile') : null;
export const userProfile = $state(
  savedProfile ? JSON.parse(savedProfile) : {
    username: '',           
    isTelegramLinked: false 
  }
);


export const teamsData = $state([]);

// Сохраняем профиль при изменениях
if (browser) {
  $effect.root(() => {
    $effect(() => {
      localStorage.setItem('himo_profile', JSON.stringify(userProfile));
    });
  });
}