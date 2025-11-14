(function () {
	let healthContainer = null;
	let currentEntityIndex = -1;
	let healthBarProgress, healthText, healthRegenText;
	let defaultHealthBar = null;
	let initialCheckTimer = null;
	let hasInitializedForCurrentEntity = false;

	// Функция для создания кастомной панели здоровья
	function createCustomHealthPanel() {
		// Создаем новую панель вручную
		healthContainer = $.CreatePanel("Panel", $.GetContextPanel(), "CustomHealthContainer");
		healthContainer.AddClass("CustomHealthContainer");
		healthContainer.hittest = true;

		// Создаем фон полоски здоровья
		var healthBarBackground = $.CreatePanel("Panel", healthContainer, "HealthBarBackground");
		healthBarBackground.AddClass("HealthBarBackground");

		// Создаем саму полоску здоровья
		healthBarProgress = $.CreatePanel("Panel", healthBarBackground, "HealthBarProgress");
		healthBarProgress.AddClass("HealthBarProgress");

		// Создаем текст здоровья
		healthText = $.CreatePanel("Label", healthContainer, "HealthText");
		healthText.AddClass("HealthText");
		healthText.text = "0 / 0";

		// Создаем текст регенерации здоровья
		healthRegenText = $.CreatePanel("Label", healthContainer, "HealthRegenText");
		healthRegenText.AddClass("HealthRegenText");
		healthRegenText.text = "+0";

		// Находим родительские элементы Dota UI
		var parentHUDElements = $.GetContextPanel().GetParent().GetParent().GetParent().FindChild("HUDElements");
		var healthManaContainer = parentHUDElements.FindChildTraverse("HealthManaContainer");

		// Находим стандартную панель здоровья Dota 2
		defaultHealthBar = healthManaContainer.FindChildTraverse("HealthContainer");

		// Перемещаем нашу панель в HealthManaContainer
		if (healthManaContainer && healthContainer) {
			healthContainer.SetParent(healthManaContainer);

			// Устанавливаем правильную позицию - второй элемент
			var children = healthManaContainer.Children();
			if (children.length > 1) {
				var targetIndex = Math.min(2, children.length - 1);
				healthManaContainer.MoveChildBefore(healthContainer, children[targetIndex]);
			}
		}

		return healthContainer;
	}

	// Функция для парсинга больших чисел из NetTables
	function parseBigNumber(value) {
		if (typeof value === 'string') {
			// Пытаемся преобразовать строку в число
			const num = Number(value);
			if (!isNaN(num) && isFinite(num)) {
				return num;
			}
			// Если число слишком большое для JavaScript, используем BigInt
			try {
				return BigInt(value);
			} catch (e) {
				// Если и это не сработает, возвращаем 0
				return 0;
			}
		}
		return Number(value) || 0;
	}

	// Улучшенная функция для форматирования огромных чисел
	function formatLargeNumber(number) {
		// Преобразуем в BigInt если это строка или если число слишком большое
		if (typeof number === 'string' || number > Number.MAX_SAFE_INTEGER) {
			try {
				const bigNum = BigInt(number);
				return formatBigInt(bigNum);
			} catch (e) {
				// Если BigInt не поддерживается, используем строковое представление
				return number.toString();
			}
		}
		return formatNormalNumber(Number(number));
	}

	// Форматирование для нормальных чисел
	function formatNormalNumber(number) {
		if (number >= 1000000000000000000) {
			return (number / 1000000000000000000).toFixed(2) + "Qt";
		} else if (number >= 1000000000000000) {
			return (number / 1000000000000000).toFixed(2) + "Q";
		} else if (number >= 1000000000000) {
			return (number / 1000000000000).toFixed(2) + "T";
		} else if (number >= 1000000000) {
			return (number / 1000000000).toFixed(2) + "B";
		} else if (number >= 1000000) {
			return (number / 1000000).toFixed(2) + "M";
		} else if (number >= 1000) {
			return (number / 1000).toFixed(1) + "K";
		}
		return Math.floor(number).toString();
	}

	// Форматирование для BigInt
	function formatBigInt(bigNum) {
		const thresholds = [
			{ value: 1000000000000000000n, suffix: "Qt" },
			{ value: 1000000000000000n, suffix: "Q" },
			{ value: 1000000000000n, suffix: "T" },
			{ value: 1000000000n, suffix: "B" },
			{ value: 1000000n, suffix: "M" },
			{ value: 1000n, suffix: "K" }
		];

		for (let i = 0; i < thresholds.length; i++) {
			const threshold = thresholds[i];
			if (bigNum >= threshold.value) {
				// Вычисляем значение с плавающей точкой
				const floatValue = Number(bigNum * 100n / threshold.value) / 100;
				return floatValue.toFixed(2) + threshold.suffix;
			}
		}
		return bigNum.toString();
	}



	// Обновление UI здоровья с поддержкой больших чисел
	function updateCustomHealth(healthData) {
		if (!healthContainer) return;

		if (!healthData) {
			healthContainer.visible = false;
			if (defaultHealthBar) {
				defaultHealthBar.visible = true;
			}
			return;
		}

		// Парсим большие числа
		var currentHealth = parseBigNumber(healthData.current_health);
		var maxHealth = parseBigNumber(healthData.max_health);
		var healthRegen = parseBigNumber(healthData.health_regen || 0);

		// Рассчитываем процент здоровья
		var healthPercent = 0;
		if (maxHealth > 0) {
			// Для больших чисел используем безопасное деление
			if (typeof maxHealth === 'bigint' && typeof currentHealth === 'bigint') {
				healthPercent = Number(currentHealth * 10000n / maxHealth) / 10000;
			} else {
				healthPercent = Number(currentHealth) / Number(maxHealth);
			}
		}

		// Обновляем ширину полоски здоровья
		healthBarProgress.style.width = (healthPercent * 100) + "%";

		// Обновляем текст здоровья с поддержкой больших чисел
		healthText.text = formatLargeNumber(currentHealth) + " / " + formatLargeNumber(maxHealth);

		// Обновляем текст регенерации
		healthRegenText.text = "+" + formatLargeNumber(healthRegen);
		healthRegenText.visible = true;

		// Обновляем цвет в зависимости от процента здоровья
		healthBarProgress.RemoveClass("HighHealth");
		healthBarProgress.RemoveClass("MediumHealth");
		healthBarProgress.RemoveClass("LowHealth");

		if (healthPercent > 0.5) {
			healthBarProgress.AddClass("HighHealth");
		} else if (healthPercent > 0.25) {
			healthBarProgress.AddClass("MediumHealth");
		} else {
			healthBarProgress.AddClass("LowHealth");
		}

		// Показываем кастомную панель и скрываем стандартную
		healthContainer.visible = true;
		if (defaultHealthBar) {
			defaultHealthBar.visible = false;
		}

		hasInitializedForCurrentEntity = true;
	}
	
	// Остановка первоначальной проверки
	function stopInitialCheck() {
		if (initialCheckTimer) {
			$.CancelScheduled(initialCheckTimer);
			initialCheckTimer = null;
		}
	}

	// Первоначальная проверка здоровья для текущего юнита
	function startInitialHealthCheck() {
		stopInitialCheck();
		hasInitializedForCurrentEntity = false;

		function checkHealth() {
			var selectedEntity = Players.GetLocalPlayerPortraitUnit();

			// Если выделенный юнит изменился, прекращаем проверку
			if (selectedEntity !== currentEntityIndex) {
				stopInitialCheck();
				return;
			}

			// Если нет выделенного юнита, продолжаем проверять
			if (selectedEntity === -1) {
				initialCheckTimer = $.Schedule(0.1, checkHealth);
				return;
			}

			// Проверяем, есть ли данные о здоровье для этого юнита
			var healthData = CustomNetTables.GetTableValue("custom_health", selectedEntity.toString());

			if (healthData) {
				// Данные найдены, обновляем здоровье
				currentEntityIndex = selectedEntity;

				// Если панель еще не создана, создаем ее
				if (!healthContainer) {
					createCustomHealthPanel();
				}

				updateCustomHealth(healthData);
				stopInitialCheck(); // Останавливаем проверку для этого юнита
			} else {
				// Данных еще нет, продолжаем проверять
				initialCheckTimer = $.Schedule(0.1, checkHealth);
			}
		}

		// Запускаем первую проверку
		initialCheckTimer = $.Schedule(0.1, checkHealth);
	}

	// Обработчик выделения юнита
	function onUnitSelected() {
		var selectedEntity = Players.GetLocalPlayerPortraitUnit();

		// Если нет выделенного юнита, скрываем панель и выходим
		if (selectedEntity === -1) {
			if (healthContainer) {
				healthContainer.visible = false;
			}
			// Показываем стандартную панель, когда нет выделения
			if (defaultHealthBar) {
				defaultHealthBar.visible = true;
			}
			currentEntityIndex = -1;
			hasInitializedForCurrentEntity = false;
			stopInitialCheck();
			return;
		}

		// Если тот же юнит и уже инициализировали, ничего не делаем
		if (selectedEntity === currentEntityIndex && hasInitializedForCurrentEntity) {
			return;
		}

		// Сохраняем предыдущий индекс для проверки изменений
		var previousEntityIndex = currentEntityIndex;
		currentEntityIndex = selectedEntity;
		hasInitializedForCurrentEntity = false;

		// Если юнит изменился, останавливаем предыдущую проверку
		if (selectedEntity !== previousEntityIndex) {
			stopInitialCheck();
		}

		// Проверяем, есть ли у выделенного юнита кастомное здоровье
		var healthData = CustomNetTables.GetTableValue("custom_health", selectedEntity.toString());

		// Если панель еще не создана, создаем ее
		if (!healthContainer) {
			createCustomHealthPanel();
		}

		if (healthData) {
			// Данные есть, сразу обновляем
			updateCustomHealth(healthData);
			stopInitialCheck();
		} else {
			// Данных нет, скрываем кастомную панель и показываем стандартную
			healthContainer.visible = false;
			if (defaultHealthBar) {
				defaultHealthBar.visible = true;
			}
			// Запускаем первоначальную проверку для этого юнита
			startInitialHealthCheck();
		}
	}

	// Слушаем изменения в CustomNetTables
	CustomNetTables.SubscribeNetTableListener("custom_health", function (tableName, key, data) {
		// Если данные изменились для текущего выделенного юнита, обновляем панель
		if (parseInt(key) === currentEntityIndex && healthContainer) {
			updateCustomHealth(data);
			// Останавливаем первоначальную проверку, так как данные получены
			stopInitialCheck();
		}
	});

	// Инициализация при загрузке
	(function initialize() {
		// Ждем пока CustomNetTables будут готовы
		if (CustomNetTables.GetAllTableValues("custom_health") === undefined) {
			$.Schedule(1, initialize);
			return;
		}

		// Подписываемся на событие выделения юнита
		GameEvents.Subscribe("dota_player_update_selected_unit", onUnitSelected);

		// Создаем панель заранее
		createCustomHealthPanel();
		healthContainer.visible = false;

		// Запускаем первоначальную проверку выделенного юнита
		$.Schedule(1, function () {
			onUnitSelected();
		});
	})();

	// Периодическая проверка выделенного юнита (на случай пропущенных событий)
	$.Schedule(0.3, function periodicCheck() {
		onUnitSelected();
		$.Schedule(0.3, periodicCheck);
	});
})();