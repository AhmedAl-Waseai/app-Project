#!/bin/zsh
set -e
cd "/Users/ahmed/Documents/untitled folder/app Project"
rm -f /tmp/personalos-logic-checks_bin
swiftc -swift-version 5 -o /tmp/personalos-logic-checks_bin \
  Features/Habits/Models/Habit.swift \
  Features/Habits/Models/HabitLog.swift \
  Features/Habits/Models/HabitSchedulePeriod.swift \
  Features/Habits/Logic/Habit+Logic.swift \
  Features/Habits/Logic/HabitLogService.swift \
  Features/Habits/Logic/DailyProgress.swift \
  Features/Habits/Logic/Weekday.swift \
  Features/Groups/Models/ItemGroup.swift \
  Features/Groups/Logic/GroupBucket.swift \
  Core/Utilities/AppLocale.swift \
  Core/Utilities/ArabicCount.swift \
  Core/Utilities/DayKey.swift \
  Tools/LogicChecks/main.swift
/tmp/personalos-logic-checks_bin
