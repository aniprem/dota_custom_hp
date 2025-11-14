--!Всякие прыколы для управлением хп и регенерации тоесть API:

--![
--берем
--* GetCustomHealth() -- Возвращает текущее здоровье(не максимальное)
--* GetCustomMaxHealth() -- Возвращает максимальное здоровье
--* GetCustomHealthPercent() -- Возвращает текущий процент имеющегося здоровья
--* GetCustomHealthRegen() -- Возвращает всю имеющуюся регенерацию
--даем
--* SetCustomHealth(new_health) -- Увеличивает текущее здоровье (можно использовать как лечение)
--* SetCustomMaxHealth(new_max_health) -- ЗАМЕНЯЕТ максимальное здоровье на новое значение (не добавляет)
--* SetMaxHealthPercent(percent) -- Единоразово увеличивает максимальное здоровье на процент, не увеличивает текущее.
--* HealCustom(heal_amount, ability) -- Лечение. Источник лечения тобиш способность или предмет идет нахрен(мне не нужен второй аргумент ability), ни цифр ни партикла нет. Делайте сами.
--* ModifyCustomHealth(health_amount) -- Прыкол который позволяет отнять или добавить Максимальное здоровье. Принимает и - и +, если пытатся отнять больше чем есть то фиг тебе.

-- GenericHeal  :Heal( GetHealth GetMaxHealth GetHealthPercent GetHealthRegen SetHealth SetMaxHealth GetHealthPercent
--==========================================================================
--*  MODIFIER_PROPERTY_CUSTOM_MAX_HEALTH_BONUS = GetModifierCustomMaxHealthBonus -- Дает бонус к максимальному хп. Не увеличивает текущее хп. Аналог из доты MODIFIER_PROPERTY_HEALTH_BONUS, MODIFIER_PROPERTY_EXTRA_HEALTH_BONUS
--*  MODIFIER_PROPERTY_CUSTOM_EXTRA_HEALTH_PERCENTAGE = GetModifierCustomExtraHealthPercentage --  Дает бонус к максималному хп в % от прошлого макс. хп. Не работает сам на себя. Аналог из доты MODIFIER_PROPERTY_EXTRA_HEALTH_PERCENTAGE
--*  MODIFIER_PROPERTY_CUSTOM_FLAT_REGEN_BONUS = GetModifierCustomFlatRegenBonus -- Дает регенерацию в числах. Аналог из доты MODIFIER_PROPERTY_HEALTH_REGEN_CONSTANT
--*  MODIFIER_PROPERTY_CUSTOM_HEALTH_REGEN_PERCENTAGE = GetModifierCustomHealthRegenPercentage -- Дает регенерацию в % от максимального хп. Аналог из доты MODIFIER_PROPERTY_HEALTH_REGEN_PERCENTAGE, MODIFIER_PROPERTY_HEALTH_REGEN_PERCENTAGE_UNIQUE
--*  MODIFIER_PROPERTY_HP_REGEN_AMPLIFY_PERCENTAGE = GetModifierCustomHPRegenAmplifyPercentage -- Уменьшает или увеличиват на процент регенерацию здоровья. Аналог из доты MODIFIER_PROPERTY_HP_REGEN_AMPLIFY_PERCENTAGE
--*  MODIFIER_PROPERTY_HEAL_AMPLIFY_PERCENTAGE_TARGET = GetModifierCustomHealAmplifyPercentageTarget -- Уменьшает или увеличиват на процент леченеие. Аналог из доты MODIFIER_PROPERTY_CUSTOM_HEAL_AMPLIFY_PERCENTAGE_TARGET
--!]
-- Объявляем кастомные свойства модификаторов
if not MODIFIER_PROPERTY_CUSTOM_MAX_HEALTH_BONUS then
    MODIFIER_PROPERTY_CUSTOM_MAX_HEALTH_BONUS = "modifier_custom_max_health_bonus"
end
if not MODIFIER_PROPERTY_CUSTOM_EXTRA_HEALTH_PERCENTAGE then
    MODIFIER_PROPERTY_CUSTOM_EXTRA_HEALTH_PERCENTAGE = "modifier_custom_extra_health_percentage"
end
if not MODIFIER_PROPERTY_CUSTOM_FLAT_REGEN_BONUS then
    MODIFIER_PROPERTY_CUSTOM_FLAT_REGEN_BONUS = "modifier_custom_flat_regen_bonus"
end
if not MODIFIER_PROPERTY_CUSTOM_HEALTH_REGEN_PERCENTAGE then
    MODIFIER_PROPERTY_CUSTOM_HEALTH_REGEN_PERCENTAGE = "modifier_custom_health_regen_percentage"
end
if not MODIFIER_PROPERTY_HP_REGEN_AMPLIFY_PERCENTAGE then
    MODIFIER_PROPERTY_HP_REGEN_AMPLIFY_PERCENTAGE = "modifier_custom_hp_regen_amplify_percentage"
end
if not MODIFIER_PROPERTY_HEAL_AMPLIFY_PERCENTAGE_TARGET then
    MODIFIER_PROPERTY_HEAL_AMPLIFY_PERCENTAGE_TARGET = "modifier_custom_heal_amplify_percentage_target"
end
if not MODIFIER_PROPERTY_CUSTOM_MIN_HEALTH then
    MODIFIER_PROPERTY_CUSTOM_MIN_HEALTH = "modifier_custom_min_health"
end

-- УПРОЩЕННЫЕ ГЛОБАЛЬНЫЕ ТАБЛИЦЫ
_G.UNIT_HEALTH = _G.UNIT_HEALTH or {} -- Основное хранилище здоровья
_G.UNIT_HEALTH_DATA = _G.UNIT_HEALTH_DATA or {} -- Дополнительные данные (регенерация, бонусы)

LinkLuaModifier("modifier_custom_properties_updater", "custom_health_system", LUA_MODIFIER_MOTION_NONE)
LinkLuaModifier("modifier_custom_no_death", "custom_health_system", LUA_MODIFIER_MOTION_NONE)

modifier_custom_no_death = class({})
function modifier_custom_no_death:IsHidden() return true end
function modifier_custom_no_death:IsPurgable() return false end
function modifier_custom_no_death:RemoveOnDeath() return false end

-- УПРОЩЕННЫЙ МОДИФИКАТОР ОБНОВЛЕНИЯ
modifier_custom_properties_updater = class({})

function modifier_custom_properties_updater:IsHidden() return true end
function modifier_custom_properties_updater:IsPurgable() return false end
function modifier_custom_properties_updater:RemoveOnDeath() return false end

function modifier_custom_properties_updater:OnCreated()
    if IsServer() then
        self:StartIntervalThink(0.5)
    end
end

function modifier_custom_properties_updater:OnIntervalThink()
    if IsServer() then
        ProcessCustomModifierProperties(self:GetParent())
    end
end

-- УПРОЩЕННАЯ ФУНКЦИЯ ДЛЯ МОДИФИКАТОРОВ
local function GetModifierSafe(modifier, func_name, default)
    if modifier and modifier[func_name] then
        local value = modifier[func_name](modifier)
        return type(value) == "number" and value or default
    end
    return default
end

-- УПРОЩЕННАЯ ФУНКЦИЯ ОБРАБОТКИ МОДИФИКАТОРОВ
function ProcessCustomModifierProperties(unit)
    if not IsServer() then return end
    local unit_index = unit:GetEntityIndex()
    
    -- Используем глобальные переменные вместо CUSTOM_HEALTH_SYSTEM
    if not _G.UNIT_HEALTH[unit_index] then return end
    
    local health_info = _G.UNIT_HEALTH[unit_index]
    local health_data = _G.UNIT_HEALTH_DATA[unit_index] or {}
    
    -- Инициализация данных в глобальных переменных
    health_info.current = health_info.current or 0
    health_info.max = health_info.max or 0
    health_data.base_health = health_data.base_health or health_info.max or 0
    health_data.base_regen = health_data.base_regen or 0
    health_data.bonus_health_regen = health_data.bonus_health_regen or 0
    
    local total_percent_regen = 0
    local total_max_health_bonus = 0
    local total_flat_regen_bonus = 0
    local total_extra_health_percentage = 0
    local total_hp_regen_amplify_percentage = 0
    local total_heal_amplify_percentage_target = 0
    local total_custom_min_health = 0
    
    -- Сбор бонусов от модификаторов
    local modifier_count = unit:GetModifierCount()
    for i = 0, modifier_count - 1 do
        local modifier_name = unit:GetModifierNameByIndex(i)
        local modifier = unit:FindModifierByName(modifier_name)
        
        if modifier then
            -- Обрабатываем все кастомные свойства модификаторов
            total_max_health_bonus = total_max_health_bonus + GetModifierSafe(modifier, "GetModifierCustomMaxHealthBonus", 0)
            total_flat_regen_bonus = total_flat_regen_bonus + GetModifierSafe(modifier, "GetModifierCustomFlatRegenBonus", 0)
            total_percent_regen = total_percent_regen + GetModifierSafe(modifier, "GetModifierCustomHealthRegenPercentage", 0)
            total_extra_health_percentage = total_extra_health_percentage + GetModifierSafe(modifier, "GetModifierCustomExtraHealthPercentage", 0)
            total_hp_regen_amplify_percentage = total_hp_regen_amplify_percentage + GetModifierSafe(modifier, "GetModifierHPRegenAmplifyPercentage", 0)
            total_heal_amplify_percentage_target = total_heal_amplify_percentage_target + GetModifierSafe(modifier, "GetModifierHealAmplifyPercentageTarget", 0)
            total_custom_min_health = total_custom_min_health + GetModifierSafe(modifier, "GetModifierCustomMinHealth", 0)
        end
    end
    
    -- ОБРАБОТКА МИНИМАЛЬНОГО ЗДОРОВЬЯ
    if total_custom_min_health == 1 then
        -- Добавляем модификатор no_death
        if not unit:HasModifier("modifier_custom_no_death") then
            unit:AddNewModifier(unit, nil, "modifier_custom_no_death", {})
        end
    else
        -- Убираем модификатор no_death
        if unit:HasModifier("modifier_custom_no_death") then
            unit:RemoveModifierByName("modifier_custom_no_death")
        end
    end
    
    -- Сохраняем старые значения
    local old_max_health = health_info.max
    local old_current_health = health_info.current
    
    -- Вычисляем новое максимальное здоровье
    local new_max_health = health_data.base_health + total_max_health_bonus
    
    -- Применяем процентные бонусы
    if total_extra_health_percentage ~= 0 then
        local percentage_bonus = new_max_health * (total_extra_health_percentage / 100)
        new_max_health = new_max_health + percentage_bonus
    end
    
    new_max_health = math.floor(new_max_health)
    
    -- Обновляем глобальные переменные если изменилось
    if health_info.max ~= new_max_health then
        health_info.max = new_max_health
        
        -- Сохраняем процент здоровья при изменении максимального
        if old_max_health > 0 then
            local health_percentage = health_info.current / old_max_health
            health_info.current = math.floor(health_info.max * health_percentage)
        else
            health_info.current = health_info.max
        end
    end
    
    -- ВЫЧИСЛЯЕМ РЕГЕНЕРАЦИЮ С ПРОЦЕНТНЫМИ БОНУСАМИ
    -- Процентная регенерация: процент от максимального здоровья
    local percent_regen_value = 0
    if total_percent_regen ~= 0 then
        percent_regen_value = health_info.max * (total_percent_regen / 100)
    end
    
    -- Базовая регенерация + плоские бонусы + процентная регенерация
    local base_calculated_regen = health_data.base_regen + total_flat_regen_bonus + percent_regen_value
    
    -- Применяем усилитель регенерации
    local new_regen = base_calculated_regen
    if total_hp_regen_amplify_percentage ~= 0 then
        new_regen = new_regen * (1 + total_hp_regen_amplify_percentage / 100)
    end
    
    -- Сохраняем усилители
    health_data.hp_regen_amplify_percentage = total_hp_regen_amplify_percentage
    health_data.heal_amplify_percentage_target = total_heal_amplify_percentage_target
    health_data.bonus_health_regen = new_regen
    
    -- Сохраняем обратно в глобальные переменные
    _G.UNIT_HEALTH_DATA[unit_index] = health_data
    _G.UNIT_HEALTH[unit_index] = health_info
end

-- БАЗОВЫЙ КЛАСС С УПРОЩЕННЫМИ ФУНКЦИЯМИ
if not CBaseEntity then
    CBaseEntity = class({})
end

-- УПРОЩЕННЫЕ ФУНКЦИИ ДЛЯ РАБОТЫ С ЗДОРОВЬЕМ
function CBaseEntity:GetCustomMaxHealth()
    if not IsServer() then return 0 end
    if not self or self:IsNull() then return 0 end
    
    if not self:HasModifier("modifier_custom_health_user") then
        return self:GetMaxHealth()
    end
    
    local unit_index = self:GetEntityIndex()
    local health_info = _G.UNIT_HEALTH[unit_index]
    
    if health_info then
        return health_info.max or 0
    end
    
    return 0
end

function CBaseEntity:GetCustomHealth()
    if not IsServer() then return 0 end
    if not self or self:IsNull() then return 0 end
    
    if not self:HasModifier("modifier_custom_health_user") then
        return self:GetHealth()
    end
    
    local unit_index = self:GetEntityIndex()
    local health_info = _G.UNIT_HEALTH[unit_index]
    
    if health_info then
        return health_info.current or 0
    end
    
    return 0
end

function CBaseEntity:GetCustomHealthPercent()
    if not IsServer() then return 0 end
    if not self or self:IsNull() then return 0 end
    
    local current_health = self:GetCustomHealth()
    local max_health = self:GetCustomMaxHealth()
    
    if max_health <= 0 then return 0 end
    
    local health_percent = (current_health / max_health) * 100
    return math.floor(health_percent * 100) / 100
end

function CBaseEntity:GetCustomHealthRegen()
    if not IsServer() then return 0 end
    if not self or self:IsNull() then return 0 end
    
    if not self:HasModifier("modifier_custom_health_user") then
        return self:GetHealthRegen()
    end
    
    local unit_index = self:GetEntityIndex()
    local health_data = _G.UNIT_HEALTH_DATA[unit_index]
    
    if health_data then
        return health_data.bonus_health_regen or 0
    end
    
    return 0
end

function CBaseEntity:SetCustomHealth(new_health)
    if not IsServer() then return false end
    if not self or self:IsNull() then return false end
    
    if not self:HasModifier("modifier_custom_health_user") then
        self:SetHealth(new_health)
        return true
    end
    
    local unit_index = self:GetEntityIndex()
    local health_info = _G.UNIT_HEALTH[unit_index]
    
    if not health_info then return false end
    
    new_health = tonumber(new_health) or 0
    local max_health = self:GetCustomMaxHealth()
    
    new_health = math.max(0, math.min(new_health, max_health))
    health_info.current = math.floor(new_health)
    
    return true
end

function CBaseEntity:HealCustom(heal_amount)
    if not IsServer() then return 0 end
    if not self or self:IsNull() then return 0 end
    
    if not self:HasModifier("modifier_custom_health_user") then
        return self:Heal(heal_amount, nil)
    end
    
    local unit_index = self:GetEntityIndex()
    local health_info = _G.UNIT_HEALTH[unit_index]
    local health_data = _G.UNIT_HEALTH_DATA[unit_index]
    
    if not health_info then return 0 end
    
    local current_health = health_info.current
    local max_health = health_info.max
    
    if current_health >= max_health then return 0 end
    
    -- Применяем усилитель лечения
    local heal_amplify = (health_data and health_data.heal_amplify_percentage_target) or 0
    local amplified_heal = heal_amount * (1 + heal_amplify / 100)
    
    local actual_heal = math.min(amplified_heal, max_health - current_health)
    health_info.current = current_health + actual_heal
    
    return actual_heal
end

function CBaseEntity:SetCustomMaxHealth(new_max_health)
    if not IsServer() then return false end
    if not self or self:IsNull() then return false end
    
    if not self:HasModifier("modifier_custom_health_user") then
        if self.SetBaseMaxHealth then
            self:SetBaseMaxHealth(new_max_health)
            return true
        end
        return false
    end
    
    local unit_index = self:GetEntityIndex()
    local health_data = _G.UNIT_HEALTH_DATA[unit_index] or {}
    
    new_max_health = math.max(1, math.floor(tonumber(new_max_health) or 1))
    health_data.base_health = new_max_health
    
    _G.UNIT_HEALTH_DATA[unit_index] = health_data
    
    return true
end

function CBaseEntity:ModifyCustomHealth(health_amount)
    if not IsServer() then return false end
    if not self or self:IsNull() then return false end
    
    if not self:HasModifier("modifier_custom_health_user") then
        local current_max_health = self:GetMaxHealth()
        local new_max_health = current_max_health + health_amount
        
        if new_max_health <= 0 then return false end
        
        if self.SetBaseMaxHealth then
            self:SetBaseMaxHealth(new_max_health)
            return true
        end
        return false
    end
    
    local unit_index = self:GetEntityIndex()
    local health_data = _G.UNIT_HEALTH_DATA[unit_index] or {}
    
    health_amount = math.floor(health_amount)
    local current_base_health = health_data.base_health or 0
    local new_base_health = current_base_health + health_amount
    
    if new_base_health <= 0 then return false end
    
    health_data.base_health = new_base_health
    _G.UNIT_HEALTH_DATA[unit_index] = health_data
    
    return true
end

function CBaseEntity:SetMaxHealthPercent(percent)
    if not IsServer() then return false end
    if not self or self:IsNull() then return false end
    
    if not self:HasModifier("modifier_custom_health_user") then
        local current_max_health = self:GetMaxHealth()
        local health_to_add = math.floor(current_max_health * (percent / 100))
        local new_max_health = current_max_health + health_to_add
        
        if self.SetBaseMaxHealth then
            self:SetBaseMaxHealth(new_max_health)
            return true
        end
        return false
    end
    
    local unit_index = self:GetEntityIndex()
    local health_data = _G.UNIT_HEALTH_DATA[unit_index] or {}
    local current_max_health = self:GetCustomMaxHealth()
    
    local health_to_add = math.floor(current_max_health * (percent / 100))
    health_data.base_health = (health_data.base_health or 0) + health_to_add
    
    _G.UNIT_HEALTH_DATA[unit_index] = health_data
    
    return true
end
