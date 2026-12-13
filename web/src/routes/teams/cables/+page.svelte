<!-- 
  Страница кабелей команды.
  Загружает список кабелей и имя команды с API.
  Позволяет фильтровать (по типу, владельцу, названию) и сортировать.
  Карточки окрашиваются в зависимости от Health Score.
  Клик по карточке ведет на страницу с деталями и измерениями.
-->

<script lang="ts">
  import { onMount } from 'svelte';
  import { page } from '$app/state';
  import { goto } from '$app/navigation';

  // --- ПОЛУЧЕНИЕ ID КОМАНДЫ ИЗ URL ---
  // Когда пользователь кликает "Перейти в раздел кабелей" на странице команд,
  // мы передаем ID команды в URL (например, /teams/cables?id=...).
  // Здесь мы его читаем, чтобы знать, кабели какой команды загружать.
  const teamId = $derived(page.url.searchParams.get('id'));

  // --- СОСТОЯНИЯ СТРАНИЦЫ ---
  let cables = $state<any[]>([]);       // Список кабелей с сервера
  let teamName = $state('Загрузка...'); // Название команды (для заголовка)
  let isLoading = $state(true);         // Флаг загрузки
  let errorMessage = $state('');        // Текст ошибки

  // --- СОСТОЯНИЯ ФИЛЬТРОВ ---
  // Эти переменные привязаны (bind) к полям поиска и выпадающим спискам.
  // При их изменении Svelte автоматически перерисовывает список кабелей.
  let searchQuery = $state('');           // Текст для поиска по названию
  let selectedType = $state('Все');       // Выбранный тип кабеля (XLR, TRS, TS)
  let selectedOwner = $state('Все');      // Выбранный владелец
  let sortValue = $state('last_test_at'); // Критерий сортировки

  // --- АВТОМАТИЧЕСКИЕ СПИСКИ ДЛЯ ФИЛЬТРОВ ---
  let allTypes = $derived([...new Set(cables.map(c => c.cable_type))]);
  let allOwners = $derived([...new Set(cables.map(c => c.assignee?.nickname).filter(Boolean))]);

  // --- ЗАГРУЗКА ДАННЫХ С СЕРВЕРА ---
  async function loadData() {
    if (!teamId) {
      errorMessage = 'Не указан ID команды';
      isLoading = false;
      return;
    }

    try {
      // 1. Загружаем имя команды (чтобы написать его в заголовке)
      const teamRes = await fetch(`/api/v1/teams/${teamId}`, { credentials: 'include' });
      if (teamRes.ok) {
        const teamData = await teamRes.json();
        teamName = teamData.name;
      }

      // 2. Загружаем список кабелей этой команды
      const cablesRes = await fetch(`/api/v1/teams/${teamId}/cables`, { credentials: 'include' });
      if (cablesRes.ok) {
        const data = await cablesRes.json();
        cables = data.items || []; 
      } else if (cablesRes.status === 401) {
        goto('/login'); // Сессия истекла
      } else {
        errorMessage = 'Не удалось загрузить кабели';
      }
    } catch (e) {
      console.error(e);
      errorMessage = 'Сервер недоступен';
    } finally {
      isLoading = false;
    }
  }

  // Запускаем загрузку данных после того, как страница отрисуется в браузере
  onMount(() => {
    loadData();
  });

  // --- ЦВЕТ КАРТОЧКИ ЗАВИСИТ ОТ HEALTH SCORE ---
  // 80-100 — зеленый, 40-79 — желтый, 0-39 — красный, null — серый.
  function getCardColor(healthScore: number | null) {
    if (healthScore === null) return 'card-none';
    if (healthScore >= 80) return 'card-green';
    if (healthScore >= 40) return 'card-yellow';
    return 'card-red';
  }
</script>

<div class="cables-page">
  <!-- ЗАГОЛОВОК: скрываем, пока грузим, чтобы не было мигания -->
  {#if !isLoading}
    <h2 class="page-title">Кабели команды “{teamName}”</h2>
  {/if}

  {#if isLoading}
    <!-- Пока грузим — пустое место -->
    <div style="height: 50vh;"></div> 
  {:else if errorMessage}
    <!-- Ошибка загрузки -->
    <p style="color: #ff4444;">{errorMessage}</p>
  {:else if cables.length === 0}
    <!-- Кабелей нет -->
    <div class="empty-state">
      <p>В этой команде пока нет кабелей.</p>
    </div>
  {:else}
    <!-- ==================== ПАНЕЛЬ ФИЛЬТРОВ ==================== -->
    <div class="filters-panel">
      <!-- Поиск по названию -->
      <div class="search-wrapper">
        <input type="text" bind:value={searchQuery} placeholder="Поиск по названию" class="search-input" />
        <svg class="search-icon" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
          <circle cx="11" cy="11" r="8"></circle>
          <line x1="21" y1="21" x2="16.65" y2="16.65"></line>
        </svg>
      </div>

      <!-- Фильтр по типу кабеля -->
      <div class="select-wrapper">
        <select class="filter-select" bind:value={selectedType}>
          <option value="Все">Все типы</option>
          {#each allTypes as type}
            <option value={type}>{type.toUpperCase()}</option>
          {/each}
        </select>
      </div>

      <!-- Фильтр по владельцу -->
      <div class="select-wrapper">
        <select class="filter-select" bind:value={selectedOwner}>
          <option value="Все">Все владельцы</option>
          {#each allOwners as owner}
            <option value={owner}>{owner}</option>
          {/each}
        </select>
      </div>

      <!-- Сортировка -->
      <div class="select-wrapper">
        <select class="filter-select" bind:value={sortValue}>
          <option value="last_test_at">По недавно добавленным</option>
          <option value="name">По названию</option>
          <option value="health_score">По Health Score</option>
        </select>
      </div>
    </div>

    <!-- ==================== СЕТКА КАБЕЛЕЙ ==================== -->
    <!-- 
      Здесь мы применяем фильтры и сортировку прямо в шаблоне:
      1. .filter() оставляет только те кабели, которые подходят под условия.
      2. .sort() сортирует их по выбранному критерию.
      3. as cable (cable.id) — ключ для Svelte, чтобы он эффективно обновлял список.
    -->
    <div class="cables-grid">
      {#each cables
        .filter(c => {
          const matchSearch = c.name.toLowerCase().includes(searchQuery.toLowerCase());
          const matchType = selectedType === 'Все' || c.cable_type === selectedType;
          const matchOwner = selectedOwner === 'Все' || (c.assignee?.nickname === selectedOwner);
          return matchSearch && matchType && matchOwner;
        })
        .sort((a, b) => {
          if (sortValue === 'name') return a.name.localeCompare(b.name);
          if (sortValue === 'health_score') return (b.health_score || 0) - (a.health_score || 0);
          const dateA = a.last_test_at ? new Date(a.last_test_at).getTime() : 0;
          const dateB = b.last_test_at ? new Date(b.last_test_at).getTime() : 0;
          return dateB - dateA; // Сначала новые
        }) as cable (cable.id)}
        
        <!-- Карточка кабеля. Цвет зависит от здоровья. Клик ведет на детали. -->
        <a href="/teams/cables/{cable.id}?teamId={teamId}" class="cable-card {getCardColor(cable.health_score)}">
          <div class="card-header">
            <h3 class="cable-name">{cable.name}</h3>
            <div class="cable-score-badge">
              {cable.health_score !== null ? `${cable.health_score}/100` : '—'}
            </div>
          </div>
          
          <div class="cable-type-tag">{cable.cable_type.toUpperCase()}</div>

          <div class="cable-details">
            <div class="detail-row">
              <span class="detail-label">Владелец:</span>
              <span class="detail-value">{cable.assignee ? cable.assignee.nickname : 'Не назначен'}</span>
            </div>
            <div class="detail-row">
              <span class="detail-label">Тестов:</span>
              <span class="detail-value">{cable.test_count}</span>
            </div>
            <div class="detail-row">
              <span class="detail-label">Последний тест:</span>
              <span class="detail-value">
                {cable.last_test_at ? new Date(cable.last_test_at).toLocaleDateString('ru-RU') : 'Нет'}
              </span>
            </div>
          </div>
        </a>
      {/each}
    </div>
  {/if}

  <!-- Кнопка возврата к списку команд -->
  <a href="/teams" class="back-btn">
    Назад к командам
  </a>
</div>

<style>
  /* --- Общий контейнер страницы --- */
  .cables-page { display: flex; flex-direction: column; width: 100%; height: 100%; padding: 40px; box-sizing: border-box; overflow-y: auto; }
  .page-title { color: #ffffff; font-size: 24px; font-weight: 700; margin: 0 0 30px 0; text-align: center; }
  .empty-state { display: flex; flex-direction: column; align-items: center; justify-content: center; height: 50vh; color: #888; font-size: 18px; }

  /* --- Панель фильтров --- */
  .filters-panel { display: flex; gap: 20px; margin-bottom: 30px; width: 100%; max-width: 1200px; margin-left: auto; margin-right: auto; }
  .search-wrapper { position: relative; flex: 1; }
  .search-input { width: 100%; padding: 14px 20px 14px 45px; background-color: #1a1a1a; border: 1px solid #333; border-radius: 25px; color: #fff; font-size: 15px; outline: none; box-sizing: border-box; transition: border-color 0.2s; }
  .search-input:focus { border-color: #ff7a00; }
  .search-input::placeholder { color: #777; }
  .search-icon { position: absolute; left: 18px; top: 50%; transform: translateY(-50%); color: #777; }

  .select-wrapper { flex: 1; position: relative; }
  .filter-select { width: 100%; padding: 14px 20px; background-color: #1a1a1a; border: 1px solid #333; border-radius: 25px; color: #fff; font-size: 15px; outline: none; appearance: none; cursor: pointer; transition: border-color 0.2s; }
  .filter-select:focus { border-color: #ff7a00; }
  .filter-select option { background-color: #1a1a1a; color: #fff; }
  .select-wrapper::after { content: '▼'; font-size: 10px; position: absolute; right: 20px; top: 50%; transform: translateY(-50%); color: #777; pointer-events: none; }

  /* --- Сетка кабелей --- */
  .cables-grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(300px, 1fr)); gap: 24px; width: 100%; max-width: 1200px; margin: 0 auto; }
  
  /* --- Карточка кабеля --- */
  .cable-card { border-radius: 16px; padding: 20px; display: flex; flex-direction: column; color: #111; box-shadow: 0 4px 15px rgba(0, 0, 0, 0.1); transition: transform 0.2s ease, box-shadow 0.2s ease; cursor: pointer; position: relative; overflow: hidden; text-decoration: none; }
  .cable-card:hover { transform: translateY(-5px); box-shadow: 0 10px 25px rgba(0, 0, 0, 0.3); }
  
  .card-header { display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; margin-bottom: 12px; }
  .cable-name { font-size: 18px; font-weight: 700; margin: 0; line-height: 1.3; flex: 1; }
  .cable-score-badge { background-color: rgba(0, 0, 0, 0.15); padding: 8px 16px; border-radius: 16px; font-weight: 800; font-size: 18px; white-space: nowrap; display: flex; align-items: center; justify-content: center; box-shadow: inset 0 1px 3px rgba(0,0,0,0.1); }
  .cable-type-tag { display: inline-block; background-color: rgba(0, 0, 0, 0.08); padding: 4px 12px; border-radius: 8px; font-size: 12px; font-weight: 700; text-transform: uppercase; letter-spacing: 0.5px; align-self: flex-start; margin-bottom: 16px; }
  
  .cable-details { display: flex; flex-direction: column; gap: 8px; margin-top: auto; border-top: 1px solid rgba(0, 0, 0, 0.1); padding-top: 12px; }
  .detail-row { display: flex; justify-content: space-between; font-size: 13px; }
  .detail-label { color: rgba(0, 0, 0, 0.6); }
  .detail-value { font-weight: 600; color: #111; }

  /* --- Цвета карточек --- */
  .card-green { background-color: #c8f2c8; }
  .card-yellow { background-color: #faed9e; }
  .card-red { background-color: #fa9e9e; }
  .card-none { background-color: #e5e5e5; }

  /* --- Красивый скроллбар --- */
  .cables-page::-webkit-scrollbar { width: 8px; }
  .cables-page::-webkit-scrollbar-track { background: transparent; }
  .cables-page::-webkit-scrollbar-thumb { background-color: #333; border-radius: 10px; }
  .cables-page::-webkit-scrollbar-thumb:hover { background-color: #ff7a00; }

  /* --- Кнопка назад --- */
  .back-btn { display: flex; justify-content: center; align-items: center; width: 100%; max-width: 320px; margin: 40px auto 20px auto; padding: 16px 20px; background-color: #1a1a1a; color: #ffffff; border: 1px solid #333; border-radius: 45px; font-size: 16px; font-weight: 600; text-decoration: none; cursor: pointer; transition: all 0.2s ease; box-sizing: border-box; }
  .back-btn:hover { border-color: #ff7a00; color: #ff7a00; box-shadow: 0 0 15px rgba(255, 122, 0, 0.15); }
</style>