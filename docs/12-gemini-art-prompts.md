# «Жуки-реставраторы»: готовые промпты для Gemini (Nano Banana)

Каждый блок копируй целиком. **Мастер-кадр** делай в новом чате. **Позу** делай в новом чате: сначала прикрепи картинку мастер-кадра, потом вставь промпт. Скачай результат и назови файл, как написано. Потом прогони папку через `cut.py` (`/mnt/project-files/conveyor-game/sprites-test/`). Gemini из России открывается через VPN.

**Пропускай промпты с пометкой «НЕ НУЖНО»** (у каждого жука это idle_0, run_2, run_3, у посетителей walk_2 и walk_3): нейтральный кадр бега я беру с мастера, лишние кадры Gemini всё равно рисует одинаковыми. Номера остальных промптов не менялись.

**Проверяй каждый кадр:** все мелкие детали на месте (шарики на антеннах, кисточка, пятна, число лапок). Если что-то пропало, переделай в новом чате.

**Готово:** муравей целиком (1–13) и мастер-кадры всех жуков (14, 27, 40, 53, 66). Дальше усач: 16, 17, 18, 21–26. Сами картины (Мона Лиза и др.) не рисуем ИИ, берём настоящие из Wikimedia.


## Часть 1. Жуки: мастер-кадры и позы


## Муравей (`ant`)

### 1. Муравей: мастер-кадр (новый чат)
Сохрани как: `ant_master.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Master character sheet: one single character centered, 3/4 top-down view as if crawling on a table, facing right, filling about 60% of the image, 1024x1024.
CHARACTER: a cheerful red-orange ant with three round body segments, two bent antennae with little balls at the tips, six thin legs, a tiny tool belt with a paintbrush.
Big head (40% of height), short legs, must be readable when shown at 64 pixels.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 2. ~~Муравей: поза idle_0 (новый чат + прикрепи ant_master.png)~~ — НЕ НУЖНО, пропусти
Причина: совпадает с мастер-кадром, вместо него берём мастер.

### 3. Муравей: поза idle_1 (новый чат + прикрепи ant_master.png)
Сохрани как: `ant_idle_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: standing still, eyes closed in a blink (only the eyelids change). The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 4. Муравей: поза run_0 (новый чат + прикрепи ant_master.png)
Сохрани как: `ant_run_0.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: exaggerated cartoon walking, step A: the FRONT and BACK legs on the near side are lifted high off the ground and stretched far forward, the middle near leg pushes back; body leans forward and is raised a little; antennae swing back. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 5. Муравей: поза run_1 (новый чат + прикрепи ant_master.png)
Сохрани как: `ant_run_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: exaggerated cartoon walking, step B (the opposite step): the MIDDLE near leg is lifted high and stretched far forward, the front and back near legs push back; body leans forward and is raised a little; antennae swing forward. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 6. ~~Муравей: поза run_2 (новый чат + прикрепи ant_master.png)~~ — НЕ НУЖНО, пропусти
Причина: Gemini повторяет позу run_0, нейтральный кадр бега берём с мастера.

### 7. ~~Муравей: поза run_3 (новый чат + прикрепи ant_master.png)~~ — НЕ НУЖНО, пропусти
Причина: Gemini повторяет позу run_1.

### 8. Муравей: поза bite_0 (новый чат + прикрепи ant_master.png)
Сохрани как: `ant_bite_0.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: about to eat: leaning forward, mouth closed, eyes focused. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 9. Муравей: поза bite_1 (новый чат + прикрепи ant_master.png)
Сохрани как: `ant_bite_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: eating: mouth wide open, leaning forward. No food and no objects in the image, all legs stay on the ground. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 10. Муравей: поза bite_2 (новый чат + прикрепи ant_master.png)
Сохрани как: `ant_bite_2.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: chomping: mouth closed, cheeks puffed, all legs stay on the ground, three small green crumbs flying to the side away from the mouth. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 11. Муравей: поза happy (новый чат + прикрепи ant_master.png)
Сохрани как: `ant_happy.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: jumping with joy, legs spread, eyes as happy upside-down arcs, big smile. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 12. Муравей: поза sleep (новый чат + прикрепи ant_master.png)
Сохрани как: `ant_sleep.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: sleeping curled up, eyes closed, a small round bubble near the head (no letters). The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 13. Муравей: поза icon (новый чат + прикрепи ant_master.png)
Сохрани как: `ant_icon.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: head-and-shoulders portrait, front view, looking at the viewer, centered, filling 80% of the image. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


## Усач (`longhorn`)

### 14. Усач: мастер-кадр (новый чат)
Сохрани как: `longhorn_master.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Master character sheet: one single character centered, 3/4 top-down view as if crawling on a table, facing right, filling about 60% of the image, 1024x1024.
CHARACTER: a slim teal-green longhorn beetle with very long striped antennae curving back, an elongated shiny shell, six legs, small round glasses on the nose.
Big head (40% of height), short legs, must be readable when shown at 64 pixels.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 15. ~~Усач: поза idle_0 (новый чат + прикрепи longhorn_master.png)~~ — НЕ НУЖНО, пропусти
Причина: совпадает с мастер-кадром, вместо него берём мастер.

### 16. Усач: поза idle_1 (новый чат + прикрепи longhorn_master.png)
Сохрани как: `longhorn_idle_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: standing still, eyes closed in a blink (only the eyelids change). The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 17. Усач: поза run_0 (новый чат + прикрепи longhorn_master.png)
Сохрани как: `longhorn_run_0.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: exaggerated cartoon walking, step A: the FRONT and BACK legs on the near side are lifted high off the ground and stretched far forward, the middle near leg pushes back; body leans forward and is raised a little; antennae swing back. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 18. Усач: поза run_1 (новый чат + прикрепи longhorn_master.png)
Сохрани как: `longhorn_run_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: exaggerated cartoon walking, step B (the opposite step): the MIDDLE near leg is lifted high and stretched far forward, the front and back near legs push back; body leans forward and is raised a little; antennae swing forward. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 19. ~~Усач: поза run_2 (новый чат + прикрепи longhorn_master.png)~~ — НЕ НУЖНО, пропусти
Причина: Gemini повторяет позу run_0, нейтральный кадр бега берём с мастера.

### 20. ~~Усач: поза run_3 (новый чат + прикрепи longhorn_master.png)~~ — НЕ НУЖНО, пропусти
Причина: Gemini повторяет позу run_1.

### 21. Усач: поза bite_0 (новый чат + прикрепи longhorn_master.png)
Сохрани как: `longhorn_bite_0.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: about to eat: leaning forward, mouth closed, eyes focused. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 22. Усач: поза bite_1 (новый чат + прикрепи longhorn_master.png)
Сохрани как: `longhorn_bite_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: eating: mouth wide open, leaning forward. No food and no objects in the image, all legs stay on the ground. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 23. Усач: поза bite_2 (новый чат + прикрепи longhorn_master.png)
Сохрани как: `longhorn_bite_2.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: chomping: mouth closed, cheeks puffed, all legs stay on the ground, three small green crumbs flying to the side away from the mouth. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 24. Усач: поза happy (новый чат + прикрепи longhorn_master.png)
Сохрани как: `longhorn_happy.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: jumping with joy, legs spread, eyes as happy upside-down arcs, big smile. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 25. Усач: поза sleep (новый чат + прикрепи longhorn_master.png)
Сохрани как: `longhorn_sleep.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: sleeping curled up, eyes closed, a small round bubble near the head (no letters). The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 26. Усач: поза icon (новый чат + прикрепи longhorn_master.png)
Сохрани как: `longhorn_icon.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: head-and-shoulders portrait, front view, looking at the viewer, centered, filling 80% of the image. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


## Пчела (`bee`)

### 27. Пчела: мастер-кадр (новый чат)
Сохрани как: `bee_master.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Master character sheet: one single character centered, 3/4 top-down view as if crawling on a table, facing right, filling about 60% of the image, 1024x1024.
CHARACTER: a plump yellow-and-black striped bee with translucent light-blue wings, a fuzzy collar, a short stinger, holding a tiny sponge.
Big head (40% of height), short legs, must be readable when shown at 64 pixels.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 28. ~~Пчела: поза idle_0 (новый чат + прикрепи bee_master.png)~~ — НЕ НУЖНО, пропусти
Причина: совпадает с мастер-кадром, вместо него берём мастер.

### 29. Пчела: поза idle_1 (новый чат + прикрепи bee_master.png)
Сохрани как: `bee_idle_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: standing still, eyes closed in a blink (only the eyelids change). The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 30. Пчела: поза run_0 (новый чат + прикрепи bee_master.png)
Сохрани как: `bee_run_0.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: exaggerated cartoon walking, step A: the FRONT and BACK legs on the near side are lifted high off the ground and stretched far forward, the middle near leg pushes back; body leans forward and is raised a little; antennae swing back. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 31. Пчела: поза run_1 (новый чат + прикрепи bee_master.png)
Сохрани как: `bee_run_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: exaggerated cartoon walking, step B (the opposite step): the MIDDLE near leg is lifted high and stretched far forward, the front and back near legs push back; body leans forward and is raised a little; antennae swing forward. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 32. ~~Пчела: поза run_2 (новый чат + прикрепи bee_master.png)~~ — НЕ НУЖНО, пропусти
Причина: Gemini повторяет позу run_0, нейтральный кадр бега берём с мастера.

### 33. ~~Пчела: поза run_3 (новый чат + прикрепи bee_master.png)~~ — НЕ НУЖНО, пропусти
Причина: Gemini повторяет позу run_1.

### 34. Пчела: поза bite_0 (новый чат + прикрепи bee_master.png)
Сохрани как: `bee_bite_0.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: about to eat: leaning forward, mouth closed, eyes focused. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 35. Пчела: поза bite_1 (новый чат + прикрепи bee_master.png)
Сохрани как: `bee_bite_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: eating: mouth wide open, leaning forward. No food and no objects in the image, all legs stay on the ground. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 36. Пчела: поза bite_2 (новый чат + прикрепи bee_master.png)
Сохрани как: `bee_bite_2.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: chomping: mouth closed, cheeks puffed, all legs stay on the ground, three small green crumbs flying to the side away from the mouth. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 37. Пчела: поза happy (новый чат + прикрепи bee_master.png)
Сохрани как: `bee_happy.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: jumping with joy, legs spread, eyes as happy upside-down arcs, big smile. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 38. Пчела: поза sleep (новый чат + прикрепи bee_master.png)
Сохрани как: `bee_sleep.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: sleeping curled up, eyes closed, a small round bubble near the head (no letters). The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 39. Пчела: поза icon (новый чат + прикрепи bee_master.png)
Сохрани как: `bee_icon.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: head-and-shoulders portrait, front view, looking at the viewer, centered, filling 80% of the image. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


## Гусеница (`caterpillar`)

### 40. Гусеница: мастер-кадр (новый чат)
Сохрани как: `caterpillar_master.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Master character sheet: one single character centered, 3/4 top-down view as if crawling on a table, facing right, filling about 60% of the image, 1024x1024.
CHARACTER: a long green caterpillar made of 6 round segments with small feet, a little red beret on the head, rosy cheeks.
Big head (40% of height), short legs, must be readable when shown at 64 pixels.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 41. ~~Гусеница: поза idle_0 (новый чат + прикрепи caterpillar_master.png)~~ — НЕ НУЖНО, пропусти
Причина: совпадает с мастер-кадром, вместо него берём мастер.

### 42. Гусеница: поза idle_1 (новый чат + прикрепи caterpillar_master.png)
Сохрани как: `caterpillar_idle_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: standing still, eyes closed in a blink (only the eyelids change). The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 43. Гусеница: поза run_0 (новый чат + прикрепи caterpillar_master.png)
Сохрани как: `caterpillar_run_0.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: exaggerated cartoon walking, step A: the FRONT and BACK legs on the near side are lifted high off the ground and stretched far forward, the middle near leg pushes back; body leans forward and is raised a little; antennae swing back. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 44. Гусеница: поза run_1 (новый чат + прикрепи caterpillar_master.png)
Сохрани как: `caterpillar_run_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: exaggerated cartoon walking, step B (the opposite step): the MIDDLE near leg is lifted high and stretched far forward, the front and back near legs push back; body leans forward and is raised a little; antennae swing forward. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 45. ~~Гусеница: поза run_2 (новый чат + прикрепи caterpillar_master.png)~~ — НЕ НУЖНО, пропусти
Причина: Gemini повторяет позу run_0, нейтральный кадр бега берём с мастера.

### 46. ~~Гусеница: поза run_3 (новый чат + прикрепи caterpillar_master.png)~~ — НЕ НУЖНО, пропусти
Причина: Gemini повторяет позу run_1.

### 47. Гусеница: поза bite_0 (новый чат + прикрепи caterpillar_master.png)
Сохрани как: `caterpillar_bite_0.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: about to eat: leaning forward, mouth closed, eyes focused. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 48. Гусеница: поза bite_1 (новый чат + прикрепи caterpillar_master.png)
Сохрани как: `caterpillar_bite_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: eating: mouth wide open, leaning forward. No food and no objects in the image, all legs stay on the ground. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 49. Гусеница: поза bite_2 (новый чат + прикрепи caterpillar_master.png)
Сохрани как: `caterpillar_bite_2.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: chomping: mouth closed, cheeks puffed, all legs stay on the ground, three small green crumbs flying to the side away from the mouth. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 50. Гусеница: поза happy (новый чат + прикрепи caterpillar_master.png)
Сохрани как: `caterpillar_happy.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: jumping with joy, legs spread, eyes as happy upside-down arcs, big smile. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 51. Гусеница: поза sleep (новый чат + прикрепи caterpillar_master.png)
Сохрани как: `caterpillar_sleep.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: sleeping curled up, eyes closed, a small round bubble near the head (no letters). The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 52. Гусеница: поза icon (новый чат + прикрепи caterpillar_master.png)
Сохрани как: `caterpillar_icon.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: head-and-shoulders portrait, front view, looking at the viewer, centered, filling 80% of the image. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


## Скарабей (`scarab`)

### 53. Скарабей: мастер-кадр (новый чат)
Сохрани как: `scarab_master.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Master character sheet: one single character centered, 3/4 top-down view as if crawling on a table, facing right, filling about 60% of the image, 1024x1024.
CHARACTER: a wide glossy bronze scarab beetle with one small horn on the head, a metallic shell with a soft rainbow sheen, six sturdy legs.
Big head (40% of height), short legs, must be readable when shown at 64 pixels.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 54. ~~Скарабей: поза idle_0 (новый чат + прикрепи scarab_master.png)~~ — НЕ НУЖНО, пропусти
Причина: совпадает с мастер-кадром, вместо него берём мастер.

### 55. Скарабей: поза idle_1 (новый чат + прикрепи scarab_master.png)
Сохрани как: `scarab_idle_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: standing still, eyes closed in a blink (only the eyelids change). The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 56. Скарабей: поза run_0 (новый чат + прикрепи ТОЛЬКО scarab_run_1.png)
Сохрани как: `scarab_run_0.png`

```
Edit the attached beetle. Keep it IDENTICAL: same bronze shell, same single horn, same face, eyes, smile, colors, outline thickness, size, camera angle and exactly the same position in the image. This beetle has NO antennae: do not add antennae, feelers or any thin lines on the head. The head has only the one horn.
Change ONLY the legs, to the opposite walking step: swap the legs. Every leg that is lifted and stretched forward in the reference must now be on the ground pushing back, and every leg that is on the ground must now be lifted high and stretched forward. The difference in the legs must be clearly visible. Still exactly six legs.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 57. Скарабей: поза run_1 (новый чат + прикрепи scarab_master.png)
Сохрани как: `scarab_run_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: exaggerated cartoon walking, step B (the opposite step): the MIDDLE near leg is lifted high and stretched far forward, the front and back near legs push back; body leans forward and is raised a little; antennae swing forward. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 58. ~~Скарабей: поза run_2 (новый чат + прикрепи scarab_master.png)~~ — НЕ НУЖНО, пропусти
Причина: Gemini повторяет позу run_0, нейтральный кадр бега берём с мастера.

### 59. ~~Скарабей: поза run_3 (новый чат + прикрепи scarab_master.png)~~ — НЕ НУЖНО, пропусти
Причина: Gemini повторяет позу run_1.

### 60. Скарабей: поза bite_0 (новый чат + прикрепи scarab_master.png)
Сохрани как: `scarab_bite_0.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: about to eat: leaning forward, mouth closed, eyes focused. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 61. Скарабей: поза bite_1 (новый чат + прикрепи scarab_master.png)
Сохрани как: `scarab_bite_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: eating: mouth wide open, leaning forward. No food and no objects in the image, all legs stay on the ground. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 62. Скарабей: поза bite_2 (новый чат + прикрепи scarab_master.png)
Сохрани как: `scarab_bite_2.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: chomping: mouth closed, cheeks puffed, all legs stay on the ground, three small green crumbs flying to the side away from the mouth. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 63. Скарабей: поза happy (новый чат + прикрепи scarab_master.png)
Сохрани как: `scarab_happy.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: jumping with joy, legs spread, eyes as happy upside-down arcs, big smile. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 64. Скарабей: поза sleep (новый чат + прикрепи scarab_master.png)
Сохрани как: `scarab_sleep.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: sleeping curled up, eyes closed, a small round bubble near the head (no letters). The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 65. Скарабей: поза icon (новый чат + прикрепи scarab_master.png)
Сохрани как: `scarab_icon.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: head-and-shoulders portrait, front view, looking at the viewer, centered, filling 80% of the image. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


## Божья коровка (`ladybug`)

### 66. Божья коровка: мастер-кадр (новый чат)
Сохрани как: `ladybug_master.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Master character sheet: one single character centered, 3/4 top-down view as if crawling on a table, facing right, filling about 60% of the image, 1024x1024.
CHARACTER: a round red ladybug with seven black spots, a black head with white cheek dots, tiny wings peeking from under the shell.
Big head (40% of height), short legs, must be readable when shown at 64 pixels.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 67. ~~Божья коровка: поза idle_0 (новый чат + прикрепи ladybug_master.png)~~ — НЕ НУЖНО, пропусти
Причина: совпадает с мастер-кадром, вместо него берём мастер.

### 68. Божья коровка: поза idle_1 (новый чат + прикрепи ladybug_master.png)
Сохрани как: `ladybug_idle_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: standing still, eyes closed in a blink (only the eyelids change). The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 69. Божья коровка: поза run_0 (новый чат + прикрепи ladybug_master.png)
Сохрани как: `ladybug_run_0.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: exaggerated cartoon walking, step A: the FRONT and BACK legs on the near side are lifted high off the ground and stretched far forward, the middle near leg pushes back; body leans forward and is raised a little; antennae swing back. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 70. Божья коровка: поза run_1 (новый чат + прикрепи ladybug_master.png)
Сохрани как: `ladybug_run_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: exaggerated cartoon walking, step B (the opposite step): the MIDDLE near leg is lifted high and stretched far forward, the front and back near legs push back; body leans forward and is raised a little; antennae swing forward. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 71. ~~Божья коровка: поза run_2 (новый чат + прикрепи ladybug_master.png)~~ — НЕ НУЖНО, пропусти
Причина: Gemini повторяет позу run_0, нейтральный кадр бега берём с мастера.

### 72. ~~Божья коровка: поза run_3 (новый чат + прикрепи ladybug_master.png)~~ — НЕ НУЖНО, пропусти
Причина: Gemini повторяет позу run_1.

### 73. Божья коровка: поза bite_0 (новый чат + прикрепи ladybug_master.png)
Сохрани как: `ladybug_bite_0.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: about to eat: leaning forward, mouth closed, eyes focused. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 74. Божья коровка: поза bite_1 (новый чат + прикрепи ladybug_master.png)
Сохрани как: `ladybug_bite_1.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: eating: mouth wide open, leaning forward. No food and no objects in the image, all legs stay on the ground. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 75. Божья коровка: поза bite_2 (новый чат + прикрепи ladybug_master.png)
Сохрани как: `ladybug_bite_2.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: chomping: mouth closed, cheeks puffed, all legs stay on the ground, three small green crumbs flying to the side away from the mouth. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 76. Божья коровка: поза happy (новый чат + прикрепи ladybug_master.png)
Сохрани как: `ladybug_happy.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: jumping with joy, legs spread, eyes as happy upside-down arcs, big smile. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 77. Божья коровка: поза sleep (новый чат + прикрепи ladybug_master.png)
Сохрани как: `ladybug_sleep.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: sleeping curled up, eyes closed, a small round bubble near the head (no letters). The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 78. Божья коровка: поза icon (новый чат + прикрепи ladybug_master.png)
Сохрани как: `ladybug_icon.png`

```
Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the position of the body center in the image. Only change the pose to: head-and-shoulders portrait, front view, looking at the viewer, centered, filling 80% of the image. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


## Часть 2. Легендарные скины
Для скина: новый чат, прикрепи мастер-кадр базового вида, вставь промпт. Потом для каждой позы: новый чат, прикрепи **кадр позы базового вида** (например `ant_run_0.png`) и вставь тот же промпт скина, заменив в конце имя файла. Позы скинов делай только те, что есть у базового жука: idle_1, run_0, run_1, bite_0–2, happy, sleep, icon (idle_0, run_2, run_3 не нужны).

### 79. Скин «Звёздный муравей»: мастер (прикрепи ant_master.png)
Сохрани как: `leg_starry_ant_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a night-sky ant: deep blue body with swirling Van Gogh style star swirls painted on it, tiny glowing yellow stars on the antenna tips.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 80. Скин «Звёздный муравей»: любая поза (прикрепи 2 картинки: кадр позы ant_*.png и leg_starry_ant_master.png)
Сохрани как: `leg_starry_ant_<поза>.png, например leg_starry_ant_run_0.png`

```
Two images are attached. Take the pose from the first image and the design from the second image. Keep exactly the pose, silhouette, size and position of the first image. Restyle it as: a night-sky ant: deep blue body with swirling Van Gogh style star swirls painted on it, tiny glowing yellow stars on the antenna tips, matching the second image exactly.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 81. Скин «Механический жук-часовщик»: мастер (прикрепи longhorn_master.png)
Сохрани как: `leg_clockwork_longhorn_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a clockwork brass longhorn beetle: polished brass and copper plates, tiny visible gears in the shell, a wind-up key on the back, antennae as thin golden springs.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 82. Скин «Механический жук-часовщик»: любая поза (прикрепи 2 картинки: кадр позы longhorn_*.png и leg_clockwork_longhorn_master.png)
Сохрани как: `leg_clockwork_longhorn_<поза>.png, например leg_clockwork_longhorn_run_0.png`

```
Two images are attached. Take the pose from the first image and the design from the second image. Keep exactly the pose, silhouette, size and position of the first image. Restyle it as: a clockwork brass longhorn beetle: polished brass and copper plates, tiny visible gears in the shell, a wind-up key on the back, antennae as thin golden springs, matching the second image exactly.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 83. Скин «Хрустальная стрекоза»: мастер (прикрепи bee_master.png)
Сохрани как: `leg_crystal_dragonfly_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a crystal dragonfly: transparent faceted glass body with prism reflections and four long iridescent wings, same body size as the original bee.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 84. Скин «Хрустальная стрекоза»: любая поза (прикрепи 2 картинки: кадр позы bee_*.png и leg_crystal_dragonfly_master.png)
Сохрани как: `leg_crystal_dragonfly_<поза>.png, например leg_crystal_dragonfly_run_0.png`

```
Two images are attached. Take the pose from the first image and the design from the second image. Keep exactly the pose, silhouette, size and position of the first image. Restyle it as: a crystal dragonfly: transparent faceted glass body with prism reflections and four long iridescent wings, same body size as the original bee, matching the second image exactly.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 85. Скин «Огненный феникс»: мастер (прикрепи caterpillar_master.png)
Сохрани как: `leg_phoenix_caterpillar_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a fire phoenix caterpillar: segments glowing orange-red like embers, a small flame crest on the head, a golden feather tail on the last segment.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 86. Скин «Огненный феникс»: любая поза (прикрепи 2 картинки: кадр позы caterpillar_*.png и leg_phoenix_caterpillar_master.png)
Сохрани как: `leg_phoenix_caterpillar_<поза>.png, например leg_phoenix_caterpillar_run_0.png`

```
Two images are attached. Take the pose from the first image and the design from the second image. Keep exactly the pose, silhouette, size and position of the first image. Restyle it as: a fire phoenix caterpillar: segments glowing orange-red like embers, a small flame crest on the head, a golden feather tail on the last segment, matching the second image exactly.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 87. Скин «Золотой скарабей Фаберже»: мастер (прикрепи scarab_master.png)
Сохрани как: `leg_faberge_scarab_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a Fabergé jewelled scarab: enamelled royal-blue shell with gold filigree lines, small inlaid gemstones, pearl-white highlights.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 88. Скин «Золотой скарабей Фаберже»: любая поза (прикрепи 2 картинки: кадр позы scarab_*.png и leg_faberge_scarab_master.png)
Сохрани как: `leg_faberge_scarab_<поза>.png, например leg_faberge_scarab_run_0.png`

```
Two images are attached. Take the pose from the first image and the design from the second image. Keep exactly the pose, silhouette, size and position of the first image. Restyle it as: a Fabergé jewelled scarab: enamelled royal-blue shell with gold filigree lines, small inlaid gemstones, pearl-white highlights, matching the second image exactly.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 89. Скин «Жук-реставратор Леонардо»: мастер (прикрепи ladybug_master.png)
Сохрани как: `myth_leonardo_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a wise Renaissance master bug: small dark-red beret, long white beard, holding a brush and a palette, sepia sketch lines decorating the shell.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 90. Скин «Жук-реставратор Леонардо»: любая поза (прикрепи 2 картинки: кадр позы ladybug_*.png и myth_leonardo_master.png)
Сохрани как: `myth_leonardo_<поза>.png, например myth_leonardo_run_0.png`

```
Two images are attached. Take the pose from the first image and the design from the second image. Keep exactly the pose, silhouette, size and position of the first image. Restyle it as: a wise Renaissance master bug: small dark-red beret, long white beard, holding a brush and a palette, sepia sketch lines decorating the shell, matching the second image exactly.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


## Часть 3. Плитки грязи (без magenta)

### 91. Плитка «Мох»
Сохрани как: `grime_moss.png`

```
Seamless tileable square texture, 1024x1024, top-down view, cute cartoon style with soft chunky shapes, flat even lighting, no outline at the edges, must still read clearly when shown at 40 pixels: soft bumpy green moss with tiny light-green dots. No text.
```

### 92. Плитка «Мох», въевшаяся (прикрепи grime_moss.png)
Сохрани как: `grime_moss_double.png`

```
Edit the attached seamless texture: make it darker and denser and add thin white crack lines across it. Keep it seamless and tileable, same style.
```

### 93. Плитка «Пыль»
Сохрани как: `grime_dust.png`

```
Seamless tileable square texture, 1024x1024, top-down view, cute cartoon style with soft chunky shapes, flat even lighting, no outline at the edges, must still read clearly when shown at 40 pixels: grey-brown dust layer with diagonal smudge strokes. No text.
```

### 94. Плитка «Пыль», въевшаяся (прикрепи grime_dust.png)
Сохрани как: `grime_dust_double.png`

```
Edit the attached seamless texture: make it darker and denser and add thin white crack lines across it. Keep it seamless and tileable, same style.
```

### 95. Плитка «Сажа»
Сохрани как: `grime_soot.png`

```
Seamless tileable square texture, 1024x1024, top-down view, cute cartoon style with soft chunky shapes, flat even lighting, no outline at the edges, must still read clearly when shown at 40 pixels: dark grey soot with a subtle grid of thin cracks. No text.
```

### 96. Плитка «Сажа», въевшаяся (прикрепи grime_soot.png)
Сохрани как: `grime_soot_double.png`

```
Edit the attached seamless texture: make it darker and denser and add thin white crack lines across it. Keep it seamless and tileable, same style.
```

### 97. Плитка «Плесень»
Сохрани как: `grime_mold.png`

```
Seamless tileable square texture, 1024x1024, top-down view, cute cartoon style with soft chunky shapes, flat even lighting, no outline at the edges, must still read clearly when shown at 40 pixels: blue-teal fuzzy mold with small round spores. No text.
```

### 98. Плитка «Плесень», въевшаяся (прикрепи grime_mold.png)
Сохрани как: `grime_mold_double.png`

```
Edit the attached seamless texture: make it darker and denser and add thin white crack lines across it. Keep it seamless and tileable, same style.
```

### 99. Плитка «Ржавчина»
Сохрани как: `grime_rust.png`

```
Seamless tileable square texture, 1024x1024, top-down view, cute cartoon style with soft chunky shapes, flat even lighting, no outline at the edges, must still read clearly when shown at 40 pixels: orange-brown rust with wavy streaks. No text.
```

### 100. Плитка «Ржавчина», въевшаяся (прикрепи grime_rust.png)
Сохрани как: `grime_rust_double.png`

```
Edit the attached seamless texture: make it darker and denser and add thin white crack lines across it. Keep it seamless and tileable, same style.
```

### 101. Плитка «Лишайник»
Сохрани как: `grime_lichen.png`

```
Seamless tileable square texture, 1024x1024, top-down view, cute cartoon style with soft chunky shapes, flat even lighting, no outline at the edges, must still read clearly when shown at 40 pixels: mustard-yellow lichen with small cross-shaped patches. No text.
```

### 102. Плитка «Лишайник», въевшаяся (прикрепи grime_lichen.png)
Сохрани как: `grime_lichen_double.png`

```
Edit the attached seamless texture: make it darker and denser and add thin white crack lines across it. Keep it seamless and tileable, same style.
```

### 103. Плитка «Лак»
Сохрани как: `cell_varnish.png`

```
Seamless tileable square texture, 1024x1024, top-down view, cute cartoon style with soft chunky shapes, flat even lighting, no outline at the edges, must still read clearly when shown at 40 pixels: glossy transparent amber varnish layer with one bright diagonal shine. No text.
```

### 104. Плитка «Смола»
Сохрани как: `cell_resin.png`

```
Seamless tileable square texture, 1024x1024, top-down view, cute cartoon style with soft chunky shapes, flat even lighting, no outline at the edges, must still read clearly when shown at 40 pixels: sticky dark amber resin with small bubbles. No text.
```

### 105. Особые клетки: замок, ключ, стрелка, туннели
Сохрани как: `special_cells_sheet.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 5 separate game objects in one row with wide magenta gaps, same size and light: 1) small golden padlock on a wooden plate, 2) small golden key, 3) carved wooden arrow plate pointing right, 4) round dark hole with a blue stone rim, 5) round dark hole with a green stone rim.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


## Часть 4. Интерфейс

### 106. Лист валют и наград
Сохрани как: `ui_sheet_currency.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 16 separate game UI icons on a 4x4 grid with wide magenta gaps, each icon centered in its cell, same size and same light: gold coin, stack of gold coins, blue crystal gem, pile of blue gems, red heart, red heart with an infinity sign, sparkle star, golden star, silver star, empty star outline, closed wooden treasure chest, open treasure chest with golden glow, purple foil card pack, blue foil card pack, gold foil card pack, piggy bank shaped like a ladybug.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 107. Лист бустеров и иконок
Сохрани как: `ui_sheet_boosters.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 16 separate game UI icons on a 4x4 grid with wide magenta gaps, each icon centered in its cell, same size and same light: ladybug inside a small glass jar, magnifying glass, hourglass with a curved arrow, butterfly net, small anthill mound with ants, small vacuum cleaner, rainbow-colored beetle, magnifying glass glowing green like an x-ray, golden padlock, golden key, gift box with a bow, calendar page, golden trophy cup, golden crown, film clapperboard, gear.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 108. UI: ui_frame_gold
Сохрани как: `ui_frame_gold.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
an ornate gold picture frame, empty inside (the inside is magenta), front view, square, centered, large, clean edges for slicing.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 109. UI: ui_button_orange
Сохрани как: `ui_button_orange.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
a wide rounded glossy orange game button, blank, no text, centered, large, clean edges for slicing.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 110. UI: ui_button_green
Сохрани как: `ui_button_green.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
a wide rounded glossy green game button, blank, no text, centered, large, clean edges for slicing.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 111. UI: ui_panel
Сохрани как: `ui_panel.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
a cream parchment panel with small gold corners, blank, centered, large, clean edges for slicing.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 112. UI: ui_card_frames
Сохрани как: `ui_card_frames.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
five card frames in a row: plain wood, bronze, silver, gold, rainbow holographic, each empty inside (magenta), centered, large, clean edges for slicing.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


## Часть 5. Музей

### 113. Зал lobby: dusty (новый чат)
Сохрани как: `hall_lobby_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: the museum entrance lobby with a ticket desk and a grand staircase. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 114. Зал lobby: restored (новый чат + прикрепи hall_lobby_dusty.png)
Сохрани как: `hall_lobby_restored.png`

```
Edit the attached image. Keep EXACTLY the same room: same camera, same architecture, walls, columns, windows, stairs, doors, chandeliers and furniture in the same places, same size 1536x1024. Only restore it: remove cobwebs, cracks, dust and the sheets on furniture, repair the plaster, polish the floor, add a few flowers in vases, warm bright light. Leave the large wall areas empty (no paintings). No people, no text.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
```

### 115. Зал renaissance: dusty (новый чат)
Сохрани как: `hall_renaissance_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: Italian Renaissance: arches, marble columns, frescoed ceiling. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 116. Зал renaissance: restored (новый чат + прикрепи hall_renaissance_dusty.png)
Сохрани как: `hall_renaissance_restored.png`

```
Edit the attached image. Keep EXACTLY the same room: same camera, same architecture, walls, columns, windows, stairs, doors, chandeliers and furniture in the same places, same size 1536x1024. Only restore it: remove cobwebs, cracks, dust and the sheets on furniture, repair the plaster, polish the floor, add a few flowers in vases, warm bright light. Leave the large wall areas empty (no paintings). No people, no text.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
```

### 117. Зал baroque: dusty (новый чат)
Сохрани как: `hall_baroque_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: Baroque: rich red walls, gilded ornaments, heavy drapes. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 118. Зал baroque: restored (новый чат + прикрепи hall_baroque_dusty.png)
Сохрани как: `hall_baroque_restored.png`

```
Edit the attached image. Keep EXACTLY the same room: same camera, same architecture, walls, columns, windows, stairs, doors, chandeliers and furniture in the same places, same size 1536x1024. Only restore it: remove cobwebs, cracks, dust and the sheets on furniture, repair the plaster, polish the floor, add a few flowers in vases, warm bright light. Leave the large wall areas empty (no paintings). No people, no text.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
```

### 119. Зал dutch_golden_age: dusty (новый чат)
Сохрани как: `hall_dutch_golden_age_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: Dutch Golden Age: dark wood panels, checkered floor, tall windows. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 120. Зал dutch_golden_age: restored (новый чат + прикрепи hall_dutch_golden_age_dusty.png)
Сохрани как: `hall_dutch_golden_age_restored.png`

```
Edit the attached image. Keep EXACTLY the same room: same camera, same architecture, walls, columns, windows, stairs, doors, chandeliers and furniture in the same places, same size 1536x1024. Only restore it: remove cobwebs, cracks, dust and the sheets on furniture, repair the plaster, polish the floor, add a few flowers in vases, warm bright light. Leave the large wall areas empty (no paintings). No people, no text.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
```

### 121. Зал ukiyo_e: dusty (новый чат)
Сохрани как: `hall_ukiyo_e_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: Japanese ukiyo-e: paper screens, tatami, cherry blossom branch. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 122. Зал ukiyo_e: restored (новый чат + прикрепи hall_ukiyo_e_dusty.png)
Сохрани как: `hall_ukiyo_e_restored.png`

```
Edit the attached image. Keep EXACTLY the same room: same camera, same architecture, walls, columns, windows, stairs, doors, chandeliers and furniture in the same places, same size 1536x1024. Only restore it: remove cobwebs, cracks, dust and the sheets on furniture, repair the plaster, polish the floor, add a few flowers in vases, warm bright light. Leave the large wall areas empty (no paintings). No people, no text.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
```

### 123. Зал romanticism: dusty (новый чат)
Сохрани как: `hall_romanticism_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: Romanticism: dramatic stormy-sky skylight, dark green walls. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 124. Зал romanticism: restored (новый чат + прикрепи hall_romanticism_dusty.png)
Сохрани как: `hall_romanticism_restored.png`

```
Edit the attached image. Keep EXACTLY the same room: same camera, same architecture, walls, columns, windows, stairs, doors, chandeliers and furniture in the same places, same size 1536x1024. Only restore it: remove cobwebs, cracks, dust and the sheets on furniture, repair the plaster, polish the floor, add a few flowers in vases, warm bright light. Leave the large wall areas empty (no paintings). No people, no text.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
```

### 125. Зал impressionism: dusty (новый чат)
Сохрани как: `hall_impressionism_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: Impressionism: bright airy hall, pastel walls, big windows to a garden. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 126. Зал impressionism: restored (новый чат + прикрепи hall_impressionism_dusty.png)
Сохрани как: `hall_impressionism_restored.png`

```
Edit the attached image. Keep EXACTLY the same room: same camera, same architecture, walls, columns, windows, stairs, doors, chandeliers and furniture in the same places, same size 1536x1024. Only restore it: remove cobwebs, cracks, dust and the sheets on furniture, repair the plaster, polish the floor, add a few flowers in vases, warm bright light. Leave the large wall areas empty (no paintings). No people, no text.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
```

### 127. Зал post_impressionism: dusty (новый чат)
Сохрани как: `hall_post_impressionism_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: Post-Impressionism: sunflower-yellow walls, bold blue doors. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 128. Зал post_impressionism: restored (новый чат + прикрепи hall_post_impressionism_dusty.png)
Сохрани как: `hall_post_impressionism_restored.png`

```
Edit the attached image. Keep EXACTLY the same room: same camera, same architecture, walls, columns, windows, stairs, doors, chandeliers and furniture in the same places, same size 1536x1024. Only restore it: remove cobwebs, cracks, dust and the sheets on furniture, repair the plaster, polish the floor, add a few flowers in vases, warm bright light. Leave the large wall areas empty (no paintings). No people, no text.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
```

### 129. Зал modern: dusty (новый чат)
Сохрани как: `hall_modern_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: Modern art: white minimal hall, geometric benches. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 130. Зал modern: restored (новый чат + прикрепи hall_modern_dusty.png)
Сохрани как: `hall_modern_restored.png`

```
Edit the attached image. Keep EXACTLY the same room: same camera, same architecture, walls, columns, windows, stairs, doors, chandeliers and furniture in the same places, same size 1536x1024. Only restore it: remove cobwebs, cracks, dust and the sheets on furniture, repair the plaster, polish the floor, add a few flowers in vases, warm bright light. Leave the large wall areas empty (no paintings). No people, no text.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
```

### 131. Зал russian_classics: dusty (новый чат)
Сохрани как: `hall_russian_classics_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: Russian classics: wooden carved details, warm ochre walls, tiled stove. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 132. Зал russian_classics: restored (новый чат + прикрепи hall_russian_classics_dusty.png)
Сохрани как: `hall_russian_classics_restored.png`

```
Edit the attached image. Keep EXACTLY the same room: same camera, same architecture, walls, columns, windows, stairs, doors, chandeliers and furniture in the same places, same size 1536x1024. Only restore it: remove cobwebs, cracks, dust and the sheets on furniture, repair the plaster, polish the floor, add a few flowers in vases, warm bright light. Leave the large wall areas empty (no paintings). No people, no text.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
```

### 133. Зал islamic_art: dusty (новый чат)
Сохрани как: `hall_islamic_art_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: Islamic art: geometric tile patterns, arches, mosaic floor. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 134. Зал islamic_art: restored (новый чат + прикрепи hall_islamic_art_dusty.png)
Сохрани как: `hall_islamic_art_restored.png`

```
Edit the attached image. Keep EXACTLY the same room: same camera, same architecture, walls, columns, windows, stairs, doors, chandeliers and furniture in the same places, same size 1536x1024. Only restore it: remove cobwebs, cracks, dust and the sheets on furniture, repair the plaster, polish the floor, add a few flowers in vases, warm bright light. Leave the large wall areas empty (no paintings). No people, no text.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
```

### 135. Зал chinese_painting: dusty (новый чат)
Сохрани как: `hall_chinese_painting_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: Chinese painting: red lacquer columns, lanterns, scroll racks. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 136. Зал chinese_painting: restored (новый чат + прикрепи hall_chinese_painting_dusty.png)
Сохрани как: `hall_chinese_painting_restored.png`

```
Edit the attached image. Keep EXACTLY the same room: same camera, same architecture, walls, columns, windows, stairs, doors, chandeliers and furniture in the same places, same size 1536x1024. Only restore it: remove cobwebs, cracks, dust and the sheets on furniture, repair the plaster, polish the floor, add a few flowers in vases, warm bright light. Leave the large wall areas empty (no paintings). No people, no text.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
```

### 137. Зал art_nouveau: dusty (новый чат)
Сохрани как: `hall_art_nouveau_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: Art Nouveau: curved floral iron work, stained glass ceiling. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 138. Зал art_nouveau: restored (новый чат + прикрепи hall_art_nouveau_dusty.png)
Сохрани как: `hall_art_nouveau_restored.png`

```
Edit the attached image. Keep EXACTLY the same room: same camera, same architecture, walls, columns, windows, stairs, doors, chandeliers and furniture in the same places, same size 1536x1024. Only restore it: remove cobwebs, cracks, dust and the sheets on furniture, repair the plaster, polish the floor, add a few flowers in vases, warm bright light. Leave the large wall areas empty (no paintings). No people, no text.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
```

### 139. Зал sculpture_garden: dusty (новый чат)
Сохрани как: `hall_sculpture_garden_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: an indoor sculpture garden with glass roof, plants and empty pedestals. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 140. Зал sculpture_garden: restored (новый чат + прикрепи hall_sculpture_garden_dusty.png)
Сохрани как: `hall_sculpture_garden_restored.png`

```
Edit the attached image. Keep EXACTLY the same room: same camera, same architecture, walls, columns, windows, stairs, doors, chandeliers and furniture in the same places, same size 1536x1024. Only restore it: remove cobwebs, cracks, dust and the sheets on furniture, repair the plaster, polish the floor, add a few flowers in vases, warm bright light. Leave the large wall areas empty (no paintings). No people, no text.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
```

### 141. Зал masterpieces: dusty (новый чат)
Сохрани как: `hall_masterpieces_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: the hall of masterpieces: deep blue velvet walls, spotlights, red rope barriers. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 142. Зал masterpieces: restored (новый чат + прикрепи hall_masterpieces_dusty.png)
Сохрани как: `hall_masterpieces_restored.png`

```
Edit the attached image. Keep EXACTLY the same room: same camera, same architecture, walls, columns, windows, stairs, doors, chandeliers and furniture in the same places, same size 1536x1024. Only restore it: remove cobwebs, cracks, dust and the sheets on furniture, repair the plaster, polish the floor, add a few flowers in vases, warm bright light. Leave the large wall areas empty (no paintings). No people, no text.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
```

### 143. Золотой зал
Сохрани как: `hall_golden.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024: a gilded golden hall with crystal chandeliers, red velvet rope barriers and large empty gold frames on the walls. No people, no text.
```

### 144. Посетитель visitor_beetle: мастер
Сохрани как: `visitor_beetle_master.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
One single character, full body, side view facing right, standing, centered, 1024x1024: a small cute beetle visitor in a long coat and a hat.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 145. Посетитель visitor_beetle: walk_0 (прикрепи visitor_beetle_master.png)
Сохрани как: `visitor_beetle_walk_0.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: walking, step A: near leg far forward, far leg back. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 146. Посетитель visitor_beetle: walk_1 (прикрепи visitor_beetle_master.png)
Сохрани как: `visitor_beetle_walk_1.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: walking, step B: the opposite step, far leg forward, near leg back. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 147. ~~Посетитель visitor_beetle: walk_2 (прикрепи visitor_beetle_master.png)~~ — НЕ НУЖНО, пропусти
Причина: повторяет walk_0.

### 148. ~~Посетитель visitor_beetle: walk_3 (прикрепи visitor_beetle_master.png)~~ — НЕ НУЖНО, пропусти
Причина: повторяет walk_1.

### 149. Посетитель visitor_beetle: look (прикрепи visitor_beetle_master.png)
Сохрани как: `visitor_beetle_look.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: looking up at a painting with admiration. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 150. Посетитель visitor_beetle: clap (прикрепи visitor_beetle_master.png)
Сохрани как: `visitor_beetle_clap.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: clapping happily. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 151. Посетитель visitor_grandma: мастер
Сохрани как: `visitor_grandma_master.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
One single character, full body, side view facing right, standing, centered, 1024x1024: a grandma ladybug with a handbag and glasses.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 152. Посетитель visitor_grandma: walk_0 (прикрепи visitor_grandma_master.png)
Сохрани как: `visitor_grandma_walk_0.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: walking, step A: near leg far forward, far leg back. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 153. Посетитель visitor_grandma: walk_1 (прикрепи visitor_grandma_master.png)
Сохрани как: `visitor_grandma_walk_1.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: walking, step B: the opposite step, far leg forward, near leg back. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 154. ~~Посетитель visitor_grandma: walk_2 (прикрепи visitor_grandma_master.png)~~ — НЕ НУЖНО, пропусти
Причина: повторяет walk_0.

### 155. ~~Посетитель visitor_grandma: walk_3 (прикрепи visitor_grandma_master.png)~~ — НЕ НУЖНО, пропусти
Причина: повторяет walk_1.

### 156. Посетитель visitor_grandma: look (прикрепи visitor_grandma_master.png)
Сохрани как: `visitor_grandma_look.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: looking up at a painting with admiration. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 157. Посетитель visitor_grandma: clap (прикрепи visitor_grandma_master.png)
Сохрани как: `visitor_grandma_clap.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: clapping happily. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 158. Посетитель visitor_kid: мастер
Сохрани как: `visitor_kid_master.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
One single character, full body, side view facing right, standing, centered, 1024x1024: a kid ant holding a balloon.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 159. Посетитель visitor_kid: walk_0 (прикрепи visitor_kid_master.png)
Сохрани как: `visitor_kid_walk_0.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: walking, step A: near leg far forward, far leg back. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 160. Посетитель visitor_kid: walk_1 (прикрепи visitor_kid_master.png)
Сохрани как: `visitor_kid_walk_1.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: walking, step B: the opposite step, far leg forward, near leg back. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 161. ~~Посетитель visitor_kid: walk_2 (прикрепи visitor_kid_master.png)~~ — НЕ НУЖНО, пропусти
Причина: повторяет walk_0.

### 162. ~~Посетитель visitor_kid: walk_3 (прикрепи visitor_kid_master.png)~~ — НЕ НУЖНО, пропусти
Причина: повторяет walk_1.

### 163. Посетитель visitor_kid: look (прикрепи visitor_kid_master.png)
Сохрани как: `visitor_kid_look.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: looking up at a painting with admiration. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 164. Посетитель visitor_kid: clap (прикрепи visitor_kid_master.png)
Сохрани как: `visitor_kid_clap.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: clapping happily. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 165. Посетитель visitor_critic: мастер
Сохрани как: `visitor_critic_master.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
One single character, full body, side view facing right, standing, centered, 1024x1024: a snail art critic with a monocle.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 166. Посетитель visitor_critic: walk_0 (прикрепи visitor_critic_master.png)
Сохрани как: `visitor_critic_walk_0.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: walking, step A: near leg far forward, far leg back. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 167. Посетитель visitor_critic: walk_1 (прикрепи visitor_critic_master.png)
Сохрани как: `visitor_critic_walk_1.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: walking, step B: the opposite step, far leg forward, near leg back. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 168. ~~Посетитель visitor_critic: walk_2 (прикрепи visitor_critic_master.png)~~ — НЕ НУЖНО, пропусти
Причина: повторяет walk_0.

### 169. ~~Посетитель visitor_critic: walk_3 (прикрепи visitor_critic_master.png)~~ — НЕ НУЖНО, пропусти
Причина: повторяет walk_1.

### 170. Посетитель visitor_critic: look (прикрепи visitor_critic_master.png)
Сохрани как: `visitor_critic_look.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: looking up at a painting with admiration. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 171. Посетитель visitor_critic: clap (прикрепи visitor_critic_master.png)
Сохрани как: `visitor_critic_clap.png`

```
Edit the attached character. Keep exactly the same design, colors, size and position. Only change the pose to: clapping happily. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


## Часть 6. Иконка приложения (сделай 4 раза, выбери лучшие)

### 172. Иконка
Сохрани как: `app_icon_v1..v4.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
App icon, square 1024x1024, no text. A thick ornate gold picture frame fills the icon. Inside: a starry night sky painting, the left half still covered with green moss grime, the right half freshly cleaned and vivid. In front: a big cheerful orange beetle with huge glossy eyes and a happy open smile, a few grime crumbs flying off to the side away from the mouth. Burgundy background around the frame. High contrast, readable at 60 pixels.
```


## Часть 7. Персонажи, декор, награды (добавлено 8 дек)


### Смотритель музея (наставник)
Сначала мастер в новом чате, потом каждая эмоция в новом чате с прикреплённым `curator_master.png`.

### 173. Смотритель: мастер (новый чат)
Сохрани как: `curator_master.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
One single character, waist-up portrait, 3/4 view facing slightly left (towards the screen centre), centered, filling about 70% of the image, 1024x1024: an old wise stag beetle museum curator with round golden glasses, a small white moustache, a burgundy waistcoat with a gold pocket watch chain, holding a big magnifying glass. Friendly and kind expression.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 174. Смотритель: talk (новый чат + прикрепи curator_master.png)
Сохрани как: `curator_talk.png`

```
Edit the attached character. Keep exactly the same design, colors, glasses, clothes, size and position. Only change the expression and pose to: talking warmly, mouth open, one front leg raised as if explaining. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 175. Смотритель: happy (новый чат + прикрепи curator_master.png)
Сохрани как: `curator_happy.png`

```
Edit the attached character. Keep exactly the same design, colors, glasses, clothes, size and position. Only change the expression and pose to: laughing with joy, eyes closed in smiles, both front legs raised. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 176. Смотритель: wow (новый чат + прикрепи curator_master.png)
Сохрани как: `curator_wow.png`

```
Edit the attached character. Keep exactly the same design, colors, glasses, clothes, size and position. Only change the expression and pose to: amazed, eyes wide, mouth round open, glasses slightly lifted. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 177. Смотритель: think (новый чат + прикрепи curator_master.png)
Сохрани как: `curator_think.png`

```
Edit the attached character. Keep exactly the same design, colors, glasses, clothes, size and position. Only change the expression and pose to: thinking, one front leg on the chin, eyes looking up. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 178. Смотритель: point (новый чат + прикрепи curator_master.png)
Сохрани как: `curator_point.png`

```
Edit the attached character. Keep exactly the same design, colors, glasses, clothes, size and position. Only change the expression and pose to: pointing to the right with the magnifying glass, encouraging smile. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 179. Смотритель: sad (новый чат + прикрепи curator_master.png)
Сохрани как: `curator_sad.png`

```
Edit the attached character. Keep exactly the same design, colors, glasses, clothes, size and position. Only change the expression and pose to: a little sad but kind, eyebrows raised in sympathy. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


### Злодеи-грязнули (лица боссов)
Мастер в новом чате, потом 2 позы с прикреплённым мастером.

### 180. Злодей «Плесень»: мастер (новый чат)
Сохрани как: `villain_mold_master.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
One single character, full body, front 3/4 view, centered, filling about 60% of the image, 1024x1024: a round wobbly green mold slime blob with fuzzy spots, small mischievous eyes and a sneaky grin. Funny villain, not scary, suitable for kids.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 181. Злодей «Плесень»: hit (новый чат + прикрепи villain_mold_master.png)
Сохрани как: `villain_mold_hit.png`

```
Edit the attached character. Keep exactly the same design and colors. Only change the pose to: hit and squished, eyes shut tight, pieces flying off, comic pain. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 182. Злодей «Плесень»: defeat (новый чат + прикрепи villain_mold_master.png)
Сохрани как: `villain_mold_defeat.png`

```
Edit the attached character. Keep exactly the same design and colors. Only change the pose to: defeated and shrunk to half size, dizzy spiral eyes, waving a tiny white flag. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 183. Злодей «Ржавчина»: мастер (новый чат)
Сохрани как: `villain_rust_master.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
One single character, full body, front 3/4 view, centered, filling about 60% of the image, 1024x1024: a chunky rusty iron beetle-like creature made of orange-brown rust flakes, grumpy eyebrows. Funny villain, not scary, suitable for kids.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 184. Злодей «Ржавчина»: hit (новый чат + прикрепи villain_rust_master.png)
Сохрани как: `villain_rust_hit.png`

```
Edit the attached character. Keep exactly the same design and colors. Only change the pose to: hit and squished, eyes shut tight, pieces flying off, comic pain. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 185. Злодей «Ржавчина»: defeat (новый чат + прикрепи villain_rust_master.png)
Сохрани как: `villain_rust_defeat.png`

```
Edit the attached character. Keep exactly the same design and colors. Only change the pose to: defeated and shrunk to half size, dizzy spiral eyes, waving a tiny white flag. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 186. Злодей «Копоть»: мастер (новый чат)
Сохрани как: `villain_soot_master.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
One single character, full body, front 3/4 view, centered, filling about 60% of the image, 1024x1024: a small dark soot cloud creature with smoky wisps, glowing yellow eyes and a smug smile. Funny villain, not scary, suitable for kids.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 187. Злодей «Копоть»: hit (новый чат + прикрепи villain_soot_master.png)
Сохрани как: `villain_soot_hit.png`

```
Edit the attached character. Keep exactly the same design and colors. Only change the pose to: hit and squished, eyes shut tight, pieces flying off, comic pain. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 188. Злодей «Копоть»: defeat (новый чат + прикрепи villain_soot_master.png)
Сохрани как: `villain_soot_defeat.png`

```
Edit the attached character. Keep exactly the same design and colors. Only change the pose to: defeated and shrunk to half size, dizzy spiral eyes, waving a tiny white flag. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 189. Злодей «Пыльный король»: мастер (новый чат)
Сохрани как: `villain_dust_king_master.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
One single character, full body, front 3/4 view, centered, filling about 60% of the image, 1024x1024: a fat grey dust bunny king with a crooked tin crown and a cape made of cobwebs, pompous grin. Funny villain, not scary, suitable for kids.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 190. Злодей «Пыльный король»: hit (новый чат + прикрепи villain_dust_king_master.png)
Сохрани как: `villain_dust_king_hit.png`

```
Edit the attached character. Keep exactly the same design and colors. Only change the pose to: hit and squished, eyes shut tight, pieces flying off, comic pain. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 191. Злодей «Пыльный король»: defeat (новый чат + прикрепи villain_dust_king_master.png)
Сохрани как: `villain_dust_king_defeat.png`

```
Edit the attached character. Keep exactly the same design and colors. Only change the pose to: defeated and shrunk to half size, dizzy spiral eyes, waving a tiny white flag. The change must be clearly visible. Keep every small detail exactly as in the reference (antenna tips, accessories, number of legs, spots, stripes).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


### Декор музея (игрок украшает залы)

### 192. Декор: decor_sheet_1
Сохрани как: `decor_sheet_1.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 16 separate museum decoration objects on a 4x4 grid with wide magenta gaps, each object centered in its cell, standing, front 3/4 view, same scale feel and same light: marble statue of a beetle on a pedestal, bronze bust on a column, red velvet bench, potted palm, red velvet rope with two gold posts, glass display case with a vase, small fountain, crystal chandelier, tall floor candelabra, oriental rug, grandfather clock, globe on a stand, harp, knight armour, potted orchid, bookshelf.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 193. Декор: decor_sheet_2
Сохрани как: `decor_sheet_2.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 16 separate museum decoration objects on a 4x4 grid with wide magenta gaps, each object centered in its cell, standing, front 3/4 view, same scale feel and same light: Greek amphora, Chinese porcelain vase, Egyptian sarcophagus, small sphinx statue, dinosaur skeleton model, butterfly collection frame, telescope, gramophone, easel with a blank canvas, sculptor's stand with clay, mosaic table, bonsai tree, stained-glass lamp, golden birdcage, marble column, small wishing well.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 194. Декор: decor_sheet_3
Сохрани как: `decor_sheet_3.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 16 separate museum decoration objects on a 4x4 grid with wide magenta gaps, each object centered in its cell, standing, front 3/4 view, same scale feel and same light: Christmas tree with gold ornaments, wrapped gifts pile, snowman, garland of lights, Halloween pumpkin lantern, cute ghost-shaped lamp, spring flower arch, cherry blossom tree in a pot, Easter egg basket, summer beach umbrella, autumn maple tree in a pot, heart-shaped balloon bunch, birthday cake on a stand, fireworks rocket set, lantern string, party confetti cannon.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


### Награды

### 195. Медали достижений
Сохрани как: `medals_sheet.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 16 separate round achievement medals on a 4x4 grid with wide magenta gaps, each medal centered, gold rim with a ribbon, a simple symbol embossed in the centre: flag, checkered flag, stack of cards, open album book, calendar, play button, picture frame, three stars, trophy cup, treasure chest, puzzle piece, magnifying glass, paintbrush, beetle, crown, heart.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 196. Сундуки и паки
Сохрани как: `chests_sheet.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 12 separate objects on a 4x3 grid with wide magenta gaps, same light: wooden chest closed, wooden chest open with glow, silver chest closed, silver chest open with glow, golden chest closed, golden chest open with glow, purple card pack sealed, purple card pack torn open with cards peeking out, golden card pack sealed, golden card pack torn open with light rays, gift box closed, gift box open with sparkles.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 197. Баннер ивента: banner_masterpiece_week
Сохрани как: `banner_masterpiece_week.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Wide event banner illustration, 1536x512, no text, leave the left third calm and simple for a title: a famous-looking painting on an easel, half covered with green grime, a little beetle cleaning it, golden frame, spotlight. Warm burgundy and gold background.
```

### 198. Баннер ивента: banner_race
Сохрани как: `banner_race.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Wide event banner illustration, 1536x512, no text, leave the left third calm and simple for a title: several cute beetles racing on a long painting canvas like a track, speed lines, finish flag. Warm burgundy and gold background.
```

### 199. Баннер ивента: banner_daily_puzzle
Сохрани как: `banner_daily_puzzle.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Wide event banner illustration, 1536x512, no text, leave the left third calm and simple for a title: a calendar page and a puzzle board with coloured squares, a beetle thinking with a magnifying glass. Warm burgundy and gold background.
```


### Колесо удачи

### 200. Колесо удачи: диск
Сохрани как: `wheel_disc.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A round prize wheel seen straight from the front, perfectly circular, centered, filling 90% of the image, 1024x1024: 8 equal sectors alternating burgundy and cream, thin gold dividers, an ornate gold rim with small round light bulbs, a gold hub in the centre. The sectors are EMPTY: no icons, no numbers, no text.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 201. Колесо удачи: стрелка и подставка
Сохрани как: `wheel_pointer_stand.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
Two separate objects side by side with a wide magenta gap, front view: 1) a gold pointer shaped like a beetle's mandible pointing straight down, with a red gem; 2) an ornate wooden and gold stand for a big round wheel, seen from the front, with an empty round space on top. No text.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


## Часть 9. UI-кит v2 (9 декабря): премиальный интерфейс

Делай каждый в новом чате, без вложений. Для 9-слайс панелей важно: рамка одинаковой толщины по всем сторонам, центр ровный. Обои (224) без пурпурного фона.

### 202. UI: ui_panel_popup
Сохрани как: `ui_panel_popup.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
A large square popup window panel: cream parchment center with a carved walnut-wood border and thin gold inner trim, small gold ornaments in the four corners, soft inner shadow. The border has the same thickness on all four sides and the corners are decorated, so it can be 9-slice stretched; the center is a flat even fill with no pattern. Front view, fills 90% of the image, 1024x1024.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 203. UI: ui_panel_small
Сохрани как: `ui_panel_small.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
A small rounded rectangle info panel: light cream center, thin walnut border with a gold line, no corner ornaments. The border has the same thickness on all four sides and the corners are decorated, so it can be 9-slice stretched; the center is a flat even fill with no pattern. Front view, 1024x1024.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 204. UI: ui_ribbon_title
Сохрани как: `ui_ribbon_title.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
A wide burgundy ribbon banner for a window title, with folded ends and a thin gold edge, empty flat middle area for text, front view, 3:1 wide, centered.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 205. UI: ui_btn_green
Сохрани как: `ui_btn_green.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
A wide glossy pill-shaped game button, juicy green with a lighter top half and darker bottom edge (3D pressable look), thin dark outline, empty (no icon, no text), front view, 3:1 wide, centered. Ends are round so the middle can be stretched.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 206. UI: ui_btn_blue
Сохрани как: `ui_btn_blue.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
Same button shape and lighting as a glossy pill-shaped game button, but bright sky blue, empty, front view, 3:1 wide, centered.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 207. UI: ui_btn_orange
Сохрани как: `ui_btn_orange.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
Same glossy pill-shaped game button, warm orange-gold, empty, front view, 3:1 wide, centered.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 208. UI: ui_btn_gray
Сохрани как: `ui_btn_gray.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
Same glossy pill-shaped game button, muted gray-beige (disabled state), empty, front view, 3:1 wide, centered.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 209. UI: ui_btn_round_sheet
Сохрани как: `ui_btn_round_sheet.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
A sheet of 4 round game buttons on a 2x2 grid with wide magenta gaps, same size and light: red round close button with a white cross, round gold-rimmed button with an empty cream center, round green button with a white play triangle, round blue button with a white back arrow.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 210. UI: ui_top_bar_slot
Сохрани как: `ui_top_bar_slot.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
A horizontal currency counter capsule for the top bar: dark walnut-wood rounded capsule with a gold rim, empty flat middle for a number, a small round green plus button attached on the right end, front view, 4:1 wide.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 211. UI: ui_tabbar
Сохрани как: `ui_tabbar.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
A bottom navigation bar for a mobile game: long walnut-wood plank with gold trim along the top edge, five equal empty round sockets evenly spaced, front view, 5:1 wide. Ends are plain so it can be stretched.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 212. UI: ui_tab_icons
Сохрани как: `ui_tab_icons.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
A sheet of 16 separate game navigation icons on a 4x4 grid with wide magenta gaps, each centered, same size and light: museum building with columns, folded map, open card album, shopping basket, gear, golden trophy, calendar, cute beetle portrait badge, house, green play triangle, padlock, green check mark, music note, speaker, phone vibrating, globe.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 213. UI: ui_toggles
Сохрани как: `ui_toggles.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
Two toggle switches side by side with a wide magenta gap: left one ON (green track, round gold knob shaped like a ladybug shell on the right), right one OFF (gray track, the same knob in gray on the left). Front view, same size.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 214. UI: ui_win_banner
Сохрани как: `ui_win_banner.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
A victory banner for the level-complete screen: wide gold-and-burgundy ribbon with three empty star sockets above it (middle one higher and larger), green laurel branches on both sides, a few confetti pieces. Empty middle of the ribbon for text. Front view, centered, wide.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 215. UI: ui_stars
Сохрани как: `ui_stars.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
Three objects on one row with wide magenta gaps, same size: a big glossy gold star with a sparkle, an empty dark star socket (engraved, same shape), a silver star. Front view.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 216. UI: ui_sunburst
Сохрани как: `ui_sunburst.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
Radiant warm golden light rays (sunburst) spreading from the center, soft glow, 12 rays, for showing behind a reward; edges fade out to the magenta background. Centered, square.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 217. UI: ui_fail_banner
Сохрани как: `ui_fail_banner.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
A 'level failed' banner: muted blue-gray ribbon slightly torn at one end with a small cute dust cloud on it, empty middle for text, front view, wide.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 218. UI: ui_play_plaque
Сохрани как: `ui_play_plaque.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
A big main 'Play' button for the home screen like in top casual games: large glossy green rounded plaque with a thick gold frame, small leaves and a tiny brush ornament on the frame corners, empty middle for text. Front view, 3:1 wide, centered.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 219. UI: ui_difficulty_badges
Сохрани как: `ui_difficulty_badges.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
Three small badges in one row with wide magenta gaps, same size: green round badge with a leaf (normal), yellow-orange round badge with one flame (hard), red round badge with two flames and a tiny skull-free warning shine (very hard). Front view.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 220. UI: ui_reward_tile
Сохрани как: `ui_reward_tile.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
A small square reward tile: cream rounded square with a gold rim and a soft inner glow, empty center, front view, centered.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 221. UI: ui_progress_bar
Сохрани как: `ui_progress_bar.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
Two items stacked with a wide magenta gap: top, an empty horizontal progress bar frame (dark walnut groove with gold rim, rounded ends); bottom, the matching fill strip (juicy green liquid with a white shine line, rounded ends). Both front view, 6:1 wide. Ends are round so the middle can be stretched.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 222. UI: ui_location_card
Сохрани как: `ui_location_card.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
A horizontal card for a list of museum halls: ornate walnut-wood frame with a gold plate area at the bottom (empty), a large empty magenta window inside the frame for a picture, front view, 2:1 wide.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 223. UI: ui_streak_icons
Сохрани как: `ui_streak_icons.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
Three icons in one row with wide magenta gaps, same size: a small glowing candle (streak 1), a brighter oil lamp (streak 2), a big golden lantern with warm glow (streak 3). Cute, cozy, museum style. Front view.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

### 224. UI: ui_wallpaper
Сохрани как: `ui_wallpaper.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
Seamless tileable wallpaper pattern for menu backgrounds: muted burgundy damask with tiny gold beetle-shaped ornaments, low contrast, flat, no lighting. Fill the whole square (no magenta in this one), 1024x1024, tiles seamlessly on all edges.
```

### 225. UI: ui_badges_misc
Сохрани как: `ui_badges_misc.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark.
A sheet of 8 small UI badges on a 4x2 grid with wide magenta gaps, same light: red notification dot, gold 'new' starburst (empty), green check circle, small clock badge, gift ribbon bow, golden key, padlock (gray), small sparkle.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors in the object.
```

## Часть 10. Фоны карточек коллекции (9 декабря)

Делай каждый в новом чате, без вложений. Фон на всю картинку, без пурпурного. Портреты жуков на карточки (отдельные 116 штук) я делаю сам через API.

### 226. Фон карточек: Сад
Сохрани как: `card_bg_garden.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a cozy flower garden: rose bushes, tulips, a watering can, soft sunny light.
```

### 227. Фон карточек: Луг
Сохрани как: `card_bg_meadow.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a summer meadow: tall grass, daisies, clover and dandelion fluff, blue sky with puffy clouds.
```

### 228. Фон карточек: Лес
Сохрани как: `card_bg_forest.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a fairy-tale forest floor: mossy logs, ferns, mushrooms, sun rays between tall trees.
```

### 229. Фон карточек: Пруд
Сохрани как: `card_bg_pond.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a calm pond: water lilies, reeds, cattails, a little wooden bridge, gentle ripples.
```

### 230. Фон карточек: Пустыня
Сохрани как: `card_bg_desert.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a warm desert: golden sand dunes, cacti, smooth stones, a clear orange-blue sky.
```

### 231. Фон карточек: Тропики
Сохрани как: `card_bg_tropics.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a lush tropical jungle: big monstera leaves, orchids, hanging vines, bright parrot-colored flowers.
```

### 232. Фон карточек: Горы
Сохрани как: `card_bg_mountains.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: alpine mountains: snowy peaks far away, edelweiss flowers and rocks in front, crisp blue sky.
```

### 233. Фон карточек: Ночь
Сохрани как: `card_bg_night.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a magical night garden: deep blue sky, big moon, stars, glowing fireflies and blue flowers.
```

### 234. Фон карточек: Пещера
Сохрани как: `card_bg_cave.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a cozy crystal cave: glowing crystals in teal and amber, stalactites, warm lantern light.
```

### 235. Фон карточек: Город
Сохрани как: `card_bg_city.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a tiny bug-sized city corner: cobblestones, a window box with flowers, lamp post, brick wall.
```

### 236. Фон карточек: Остров
Сохрани как: `card_bg_island.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a sunny island beach: palm leaves, seashells, turquoise sea, white sand.
```

### 237. Фон карточек: Королевский сад
Сохрани как: `card_bg_royal_garden.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a royal palace garden: trimmed hedges, a marble fountain, golden gates, red roses.
```

## Часть 11. Портреты редких карточек 4★ и 5★ (9 декабря)

Каждый в новом чате, прикрепи мастер-кадр вида (указан). Остальные карточки рисуются кодом на фонах наборов.

### 238. Карточка 4★: Пионовая пчела (прикрепи bee_master.png)
Сохрани как: `card_sp_garden_8.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Peony Bee" from the Garden collection: main body colour #F4C542, secondary colour #862A36, with polka dots, with a small decorative horn, softly glowing. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 239. Карточка 5★: Великая садовая гусеница (прикрепи caterpillar_master.png)
Сохрани как: `card_sp_garden_9.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Grand Garden Caterpillar" from the Garden collection: main body colour #E0475B, secondary colour #915260, with stripes, wearing a tiny golden crown, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 240. Карточка 4★: Радужный скарабей (прикрепи scarab_master.png)
Сохрани как: `card_sp_meadow_8.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Rainbow Scarab" from the Meadow collection: main body colour #E8842C, secondary colour #6F782C, with stripes, wearing a small hat. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 241. Карточка 5★: Солнечный муравей (прикрепи ant_master.png)
Сохрани как: `card_sp_meadow_9.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Sunlit Ant" from the Meadow collection: main body colour #B9C94A, secondary colour #917D2D, with round spots, wearing a tiny golden crown, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 242. Карточка 4★: Туманный муравей (прикрепи ant_master.png)
Сохрани как: `card_sp_forest_8.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Misty Ant" from the Forest collection: main body colour #5E7D3A, secondary colour #254418, with round spots, with a small decorative horn, softly glowing. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 243. Карточка 5★: Древний усач (прикрепи longhorn_master.png)
Сохрани как: `card_sp_forest_9.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Ancient Longhorn" from the Forest collection: main body colour #3E7228, secondary colour #523F29, with a zigzag pattern, wearing a tiny golden crown, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 244. Карточка 4★: Зеркальный усач (прикрепи longhorn_master.png)
Сохрани как: `card_sp_pond_8.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Mirror Longhorn" from the Pond collection: main body colour #C9E4F2, secondary colour #2E5577, with a zigzag pattern, wearing a small hat. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 245. Карточка 5★: Жемчужная пчела (прикрепи bee_master.png)
Сохрани как: `card_sp_pond_9.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Pearl Bee" from the Pond collection: main body colour #4E8FC7, secondary colour #42746C, with little star marks, wearing a tiny golden crown, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 246. Карточка 4★: Фараонова пчела (прикрепи bee_master.png)
Сохрани как: `card_sp_desert_8.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Pharaoh Bee" from the Desert collection: main body colour #F2D9A0, secondary colour #866A39, with little star marks, with a small decorative horn, softly glowing. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 247. Карточка 5★: Золотая гусеница (прикрепи caterpillar_master.png)
Сохрани как: `card_sp_desert_9.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Golden Caterpillar" from the Desert collection: main body colour #E0B160, secondary colour #784622, wearing a tiny golden crown, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 248. Карточка 4★: Тигровая гусеница (прикрепи caterpillar_master.png)
Сохрани как: `card_sp_tropics_8.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Tiger Caterpillar" from the Tropics collection: main body colour #F4D03F, secondary colour #1C6349, wearing a small hat. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 249. Карточка 5★: Закатный скарабей (прикрепи scarab_master.png)
Сохрани как: `card_sp_tropics_9.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Sunset Scarab" from the Tropics collection: main body colour #2FA67A, secondary colour #915418, with polka dots, wearing a tiny golden crown, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 250. Карточка 4★: Хрустальный скарабей (прикрепи scarab_master.png)
Сохрани как: `card_sp_mountains_8.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Crystal Scarab" from the Mountains collection: main body colour #7DB8EC, secondary colour #545D69, with polka dots, with a small decorative horn, softly glowing. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 251. Карточка 5★: Небесный муравей (прикрепи ant_master.png)
Сохрани как: `card_sp_mountains_9.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Sky Ant" from the Mountains collection: main body colour #8C9BB0, secondary colour #8B8E92, with stripes, wearing a tiny golden crown, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 252. Карточка 4★: Сияющий муравей (прикрепи ant_master.png)
Сохрани как: `card_sp_night_8.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Aurora Ant" from the Night collection: main body colour #C9D86B, secondary colour #232549, with stripes, wearing a small hat. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 253. Карточка 5★: Кометный усач (прикрепи longhorn_master.png)
Сохрани как: `card_sp_night_9.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Comet Longhorn" from the Night collection: main body colour #3B3F7A, secondary colour #403664, with round spots, wearing a tiny golden crown, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 254. Карточка 4★: Самоцветный усач (прикрепи longhorn_master.png)
Сохрани как: `card_sp_cave_8.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Gem Longhorn" from the Cave collection: main body colour #3A2A22, secondary colour #403649, with round spots, with a small decorative horn, softly glowing. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 255. Карточка 5★: Алмазная пчела (прикрепи bee_master.png)
Сохрани как: `card_sp_cave_9.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Diamond Bee" from the Cave collection: main body colour #6B5B7A, secondary colour #36393D, with a zigzag pattern, wearing a tiny golden crown, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 256. Карточка 4★: Музейная пчела (прикрепи bee_master.png)
Сохрани как: `card_sp_city_8.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Museum Bee" from the City collection: main body colour #4E8FC7, secondary colour #603324, with a zigzag pattern, wearing a small hat. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 257. Карточка 5★: Столичная гусеница (прикрепи caterpillar_master.png)
Сохрани как: `card_sp_city_9.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Metro Caterpillar" from the City collection: main body colour #A0553C, secondary colour #36393D, with little star marks, wearing a tiny golden crown, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 258. Карточка 4★: Маячный скарабей (прикрепи scarab_master.png)
Сохрани как: `card_sp_island_8.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Lighthouse Scarab" from the Island collection: main body colour #1F7A8C, secondary colour #196975, with little star marks, with a small decorative horn, softly glowing. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 259. Карточка 5★: Океанский муравей (прикрепи ant_master.png)
Сохрани как: `card_sp_island_9.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Ocean Ant" from the Island collection: main body colour #2BB0C4, secondary colour #915245, wearing a tiny golden crown, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 260. Карточка 4★: Имперский муравей (прикрепи ant_master.png)
Сохрани как: `card_sp_royal_garden_8.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Imperial Ant" from the Royal Garden collection: main body colour #F5EAD8, secondary colour #826227, wearing a small hat. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 261. Карточка 5★: Королевский усач (прикрепи longhorn_master.png)
Сохрани как: `card_sp_royal_garden_9.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Royal Longhorn" from the Royal Garden collection: main body colour #D9A441, secondary colour #55192E, with polka dots, wearing a tiny golden crown, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 262. Карточка 4★: Неоновая пчела (прикрепи bee_master.png)
Сохрани как: `card_sp_weekly_1.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Neon Bee" from the weekly special collection: main body colour #39FF88, secondary colour #0B6E4F, with stripes, wearing round glasses, softly glowing. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 263. Карточка 5★: Ночной муравей (прикрепи ant_master.png)
Сохрани как: `card_sp_weekly_2.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Night Ant" from the weekly special collection: main body colour #2A2F6B, secondary colour #0E1030, with little star marks, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 264. Карточка 4★: Кометный усач (прикрепи longhorn_master.png)
Сохрани как: `card_sp_weekly_3.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Comet Longhorn" from the weekly special collection: main body colour #7DB8EC, secondary colour #2B5E8C, with a zigzag pattern, with a small decorative horn, softly glowing. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 265. Карточка 5★: Сияющая гусеница (прикрепи caterpillar_master.png)
Сохрани как: `card_sp_weekly_4.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Aurora Caterpillar" from the weekly special collection: main body colour #9AF0D2, secondary colour #6C5BA8, with stripes, wearing a small flower, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 266. Карточка 4★: Позолоченный скарабей (прикрепи scarab_master.png)
Сохрани как: `card_sp_weekly_5.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Gilded Scarab" from the weekly special collection: main body colour #F4C542, secondary colour #8C5A1E, with polka dots, wearing a tiny golden crown, softly glowing. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 267. Карточка 5★: Радужная божья коровка (прикрепи ladybug_master.png)
Сохрани как: `card_sp_weekly_6.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Rainbow Ladybug" from the weekly special collection: main body colour #FF6B6B, secondary colour #5B9BD5, with round spots, wearing a ribbon bow, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 268. Карточка 4★: Хрустальная пчела (прикрепи bee_master.png)
Сохрани как: `card_sp_weekly_7.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Crystal Bee" from the weekly special collection: main body colour #DDF3FF, secondary colour #7DB8EC, with little star marks, wearing a small hat, softly glowing. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 269. Карточка 5★: Лавовый муравей (прикрепи ant_master.png)
Сохрани как: `card_sp_weekly_8.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Lava Ant" from the weekly special collection: main body colour #FF5A1F, secondary colour #5A1408, with a zigzag pattern, with a small decorative horn, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

## Часть 12. Ивенты на 3 месяца (10 декабря): Зимняя сказка, Тайны запасника, Прогулка по музею, Мастерская, Слава музея

Порядок важности: сначала блок А (Зимняя сказка, нужен к 15 декабря), остальное можно позже. Всё в том же стиле, что и залы и UI-кит. Карточки и скины: прикрепи мастер-кадр жука, как раньше.


## А. Зимняя сказка (15 дек – 11 янв): альбом, адвент-календарь, новогодний пропуск

### 270. Баннер ивента: banner_winter_tale (новый чат)
Сохрани как: `banner_winter_tale.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Wide event banner illustration, 1536x512, no text, leave the left third calm and simple for a title: a snowy museum courtyard at night with a big decorated fir tree, warm glowing windows, two cute beetles hanging a golden star garland, soft falling snow. Deep blue and warm gold palette.
```

### 271. Иконка ивента: icon_event_winter (новый чат)
Сохрани как: `icon_event_winter.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
One round event badge icon, 1024x1024, centered, filling 80%: a sparkling snowflake over a tiny gift box inside a thick golden ring with a small ribbon at the bottom. Must read clearly at 64 pixels.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 272. Фон экрана ивента: bg_event_winter (новый чат)
Сохрани как: `bg_event_winter.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
Vertical mobile game screen background, 1024x1536, no characters: a cozy winter museum hall at evening: frosted tall windows, fir garlands with warm lights along the top, presents and a small decorated tree in the bottom corners, soft snow outside. The CENTRAL area (about 70% width, from 20% to 85% height) must be calm, low-detail and evenly lit, because the game board is drawn on top of it. Details only around the edges.
```

### 273. Фон карточек: Снежный сад (новый чат)
Сохрани как: `card_bg_winter_garden.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a snowy garden with frosted rose bushes, a little lantern, gentle snowfall, blue evening light.
```

### 274. Фон карточек: Каток на пруду (новый чат)
Сохрани как: `card_bg_winter_rink.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a frozen pond used as a skating rink, fir trees around with snow caps, string lights, pastel winter sky.
```

### 275. Фон карточек: Ёлка в зале (новый чат)
Сохрани как: `card_bg_winter_tree.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a grand museum hall with a big decorated fir tree in the corner, golden ornaments, gifts on the floor, warm lights.
```

### 276. Фон карточек: Пряничная кухня (новый чат)
Сохрани как: `card_bg_winter_ginger.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a cozy kitchen with gingerbread cookies cooling on a tray, cinnamon sticks, a teapot and warm oven glow.
```

### 277. Фон карточек: Северное сияние (новый чат)
Сохрани как: `card_bg_winter_aurora.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a quiet snowy pine forest under green and violet northern lights, starry sky, soft glow on the snow.
```

### 278. Фон карточек: У камина (новый чат)
Сохрани как: `card_bg_winter_fireplace.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a cozy fireplace with a crackling fire, knitted stockings, a rocking chair with a plaid blanket, warm orange light.
```

### 279. Карточка 5★: Снежинковый муравей (прикрепи ant_master.png)
Сохрани как: `card_sp_winter_1.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Snowflake Ant" from the Winter Tale collection: main body colour #BFE6FF, secondary colour #2E5D9A, with snowflake patterns, with tiny icicles on the antenna balls, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 280. Карточка 4★: Пряничная гусеница (прикрепи caterpillar_master.png)
Сохрани как: `card_sp_winter_2.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Gingerbread Caterpillar" from the Winter Tale collection: main body colour #C77B3A, secondary colour #FFFFFF, with white icing zigzags, wearing a tiny candy-cane, softly glowing. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 281. Карточка 5★: Скарабей снежный шар (прикрепи scarab_master.png)
Сохрани как: `card_sp_winter_3.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Snow Globe Scarab" from the Winter Tale collection: main body colour #3D6FD1, secondary colour #F4C542, with a shell like a snow globe with a tiny house inside, softly glowing. Add one or two small themed details that fit the name. Legendary: luxurious gold trims, sparkles and a radiant aura. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 282. Карточка 4★: Гирляндная пчела (прикрепи bee_master.png)
Сохрани как: `card_sp_winter_4.png`

```
Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. Turn it into a collectible card character called "Garland Bee" from the Winter Tale collection: main body colour #F4C542, secondary colour #2F8F4E, with stripes, wearing a tiny fir garland with little lights, softly glowing. Add one or two small themed details that fit the name. Epic: ornate details and a soft glow. Big glossy friendly eyes, no text, no letters.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 283. Скин «Снежинка»: мастер (прикрепи ant_master.png)
Сохрани как: `leg_snowflake_ant_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a frosty ice-blue ant with white snowflake patterns on every segment, frosted crystal antenna balls, a gentle cold shimmer.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 284. Скин «Пряничная божья коровка»: мастер (прикрепи ladybug_master.png)
Сохрани как: `leg_gingerbread_ladybug_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a gingerbread ladybug: warm cookie-brown shell, white icing dots instead of black spots, little candy buttons.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 285. Лист адвент-календаря и зимних наград (новый чат)
Сохрани как: `ui_sheet_winter.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 16 separate game icons on a 4x4 grid with wide magenta gaps, each icon centered in its cell, same size, same outline thickness and same light: closed small wooden advent door with a gold knob, open small wooden advent door with warm light inside, snowflake token coin (blue and gold), stack of snowflake token coins, red Christmas ornament, gold Christmas ornament, candy cane, cup of hot cocoa with marshmallows, knitted mittens, golden bell with a ribbon, holly wreath, red present box with gold ribbon, blue present box with silver ribbon, wooden sled, star tree topper, winter lantern with a candle.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


## Б. Тайны запасника (12 янв – 8 фев): раскопки 6×8

### 286. Баннер ивента: banner_dig (новый чат)
Сохрани как: `banner_dig.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Wide event banner illustration, 1536x512, no text, leave the left third calm and simple for a title: a cute beetle with a brush and a lantern uncovering a golden vase from a dusty storage room floor, wooden crates and sheets around, sparkles of discovery. Warm brown, burgundy and gold palette.
```

### 287. Иконка ивента: icon_event_dig (новый чат)
Сохрани как: `icon_event_dig.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
One round event badge icon, 1024x1024, centered, filling 80%: a soft paintbrush crossed with a little golden key over a dust cloud inside a thick golden ring with a small ribbon at the bottom. Must read clearly at 64 pixels.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 288. Фон экрана ивента: bg_event_dig (новый чат)
Сохрани как: `bg_event_dig.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
Vertical mobile game screen background, 1024x1536, no characters: a museum storage room seen from above: wooden floorboards, stacked crates, covered statues and rolled carpets around the edges, a hanging lamp light from the top. The CENTRAL area (about 70% width, from 20% to 85% height) must be calm, low-detail and evenly lit, because the game board is drawn on top of it. Details only around the edges.
```

### 289. Лист раскопок: пыль, жетоны, находки (новый чат)
Сохрани как: `ui_sheet_dig.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 16 separate game icons on a 4x4 grid with wide magenta gaps, each icon centered in its cell, same size, same outline thickness and same light: square tile of thick grey dust mound, square tile of medium dust, square tile of thin dust with floorboards showing, square tile of clean polished parquet, brush token (wooden brush with gold band), golden brush token, small bellows (air puff tool), magnifying glass, broken pottery shard, gold coin half buried, blue gem half buried, small golden key, small wooden crate closed, small wooden crate open with glow, sparkle burst, cobweb in a corner.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 290. Экспонаты запасника (8 штук) (новый чат)
Сохрани как: `dig_exhibits.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 8 separate game icons on a 4x2 grid with wide magenta gaps, each icon centered in its cell, same size, same outline thickness and same light: ancient Greek amphora vase, knight helmet with a feather, golden pharaoh mask, antique music box, old world globe on a stand, gramophone with a brass horn, jeweled egg on a stand, small marble statue bust (no face details, smooth).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 291. Скин «Скарабей-археолог»: мастер (прикрепи scarab_master.png)
Сохрани как: `leg_archaeologist_scarab_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: an archaeologist scarab: sandy khaki shell with brown map lines and a small compass pattern, dusty gold edges, tiny dig-site flags painted on the shell.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


## В. Прогулка по музею (9 фев – 1 мар): настольная игра с кубиком + Валентинов день

### 292. Баннер ивента: banner_board (новый чат)
Сохрани как: `banner_board.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Wide event banner illustration, 1536x512, no text, leave the left third calm and simple for a title: a big board-game path winding through museum halls, a giant wooden dice rolling, a cute ladybug riding a golden pawn, confetti. Warm burgundy, cream and gold palette.
```

### 293. Иконка ивента: icon_event_board (новый чат)
Сохрани как: `icon_event_board.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
One round event badge icon, 1024x1024, centered, filling 80%: a cream wooden dice with red dots tilted on a golden star inside a thick golden ring with a small ribbon at the bottom. Must read clearly at 64 pixels.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 294. Фон экрана ивента: bg_event_board (новый чат)
Сохрани как: `bg_event_board.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
Vertical mobile game screen background, 1024x1536, no characters: a museum atrium seen from above: marble floor with a soft pattern, potted plants and velvet rope posts around the edges, warm sunlight from a glass roof. The CENTRAL area (about 70% width, from 20% to 85% height) must be calm, low-detail and evenly lit, because the game board is drawn on top of it. Details only around the edges.
```

### 295. Клетки настольной игры (новый чат)
Сохрани как: `ui_sheet_board.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 16 separate game icons on a 4x4 grid with wide magenta gaps, each icon centered in its cell, same size, same outline thickness and same light: round stone plaque tile, plain, round plaque tile with a gold coin, round plaque tile with a blue gem, round plaque tile with a card pack, round plaque tile with a small chest, round plaque tile with an up arrow (shortcut), round plaque tile with a grey dust cloud (trap), round plaque tile with a golden star, start tile with a little flag, finish tile with a golden trophy, round plaque tile with a heart, round plaque tile with a question mark shape made of dots (mystery), round plaque tile with a lightning bolt (double), round plaque tile with a rewind arrow (go back), round plaque tile with a key, round plaque tile with a dice.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 296. Кубик без точек (4 ракурса) (новый чат)
Сохрани как: `dice_sheet.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 4 renders of the same chunky cream wooden dice with rounded corners and NO dots on any face (the dots are added in the game), on a 2x2 grid with wide magenta gaps: straight front view, tilted 30 degrees, tumbling in the air with motion lines, landed with a little dust puff.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 297. Фон карточек: Валентинки (новый чат)
Сохрани как: `card_bg_valentine.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a cozy room with pink-red heart garlands, roses in a vase, a box of chocolates, soft warm candle light (use red and warm rose tones, not magenta).
```

### 298. Скин «Влюблённая божья коровка»: мастер (прикрепи ladybug_master.png)
Сохрани как: `leg_valentine_ladybug_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a sweetheart ladybug: glossy cherry-red shell with small heart-shaped spots instead of round ones, golden rim, tiny rose painted near the head.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 299. Баннер ивента: banner_valentine (новый чат)
Сохрани как: `banner_valentine.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Wide event banner illustration, 1536x512, no text, leave the left third calm and simple for a title: two cute ladybugs sharing a heart-shaped painting in a golden frame, rose petals floating, warm candle light. Warm red, cream and gold palette.
```


## Г. Мастерская реставратора (2 – 29 мар): слияние 7×9 + весна

### 300. Баннер ивента: banner_merge (новый чат)
Сохрани как: `banner_merge.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Wide event banner illustration, 1536x512, no text, leave the left third calm and simple for a title: a cozy restoration workshop table with paint tubes, frames, a clock and stained glass pieces, a cute beetle in an apron combining two paint tubes with a sparkle. Warm wood, burgundy and gold palette.
```

### 301. Иконка ивента: icon_event_merge (новый чат)
Сохрани как: `icon_event_merge.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
One round event badge icon, 1024x1024, centered, filling 80%: two paint tubes merging into a golden palette with a sparkle inside a thick golden ring with a small ribbon at the bottom. Must read clearly at 64 pixels.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 302. Фон экрана ивента: bg_event_merge (новый чат)
Сохрани как: `bg_event_merge.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
Vertical mobile game screen background, 1024x1536, no characters: a restorer's wooden workbench seen from above: tools, rags and jars along the edges, a large clean empty wooden board area in the centre, warm lamp light. The CENTRAL area (about 70% width, from 20% to 85% height) must be calm, low-detail and evenly lit, because the game board is drawn on top of it. Details only around the edges.
```

### 303. Цепочка «Краски» (6 ступеней) (новый чат)
Сохрани как: `merge_chain_paint.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 6 separate game icons on a 3x2 grid with wide magenta gaps, each icon centered in its cell, same size, same outline thickness and same light: 1) one drop of paint, 2) small paint tube, 3) palette with three colours, 4) set of brushes in a jar, 5) small easel with a canvas, 6) finished painting in a golden frame.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 304. Цепочка «Рамы» (6 ступеней) (новый чат)
Сохрани как: `merge_chain_frame.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 6 separate game icons on a 3x2 grid with wide magenta gaps, each icon centered in its cell, same size, same outline thickness and same light: 1) thin wooden stick, 2) wooden plank, 3) carved wooden corner, 4) simple wooden frame, 5) carved wooden frame, 6) gilded ornate frame.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 305. Цепочка «Стекло» (6 ступеней) (новый чат)
Сохрани как: `merge_chain_glass.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 6 separate game icons on a 3x2 grid with wide magenta gaps, each icon centered in its cell, same size, same outline thickness and same light: 1) little pile of sand, 2) glass shard, 3) round lens, 4) magnifying glass, 5) stained glass piece, 6) round stained glass window.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 306. Цепочка «Часы» (6 ступеней) (новый чат)
Сохрани как: `merge_chain_clock.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 6 separate game icons on a 3x2 grid with wide magenta gaps, each icon centered in its cell, same size, same outline thickness and same light: 1) small gear, 2) coil spring, 3) clockwork mechanism, 4) pocket watch, 5) mantel clock, 6) grandfather clock.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 307. Генераторы мастерской (новый чат)
Сохрани как: `merge_generators.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 4 separate game icons on a 2x2 grid with wide magenta gaps, each icon centered in its cell, same size, same outline thickness and same light: wooden toolbox with paint tubes peeking out, small paint cabinet with drawers, little glass furnace with orange glow, clockmaker's box with gears.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 308. Фон карточек: Весна (новый чат)
Сохрани как: `card_bg_spring.png`

```
STYLE: cute cozy mobile-game background art, soft painterly cartoon shading, warm and bright, low detail in the CENTER (a character card portrait will be placed on top), more detail at the edges, gentle vignette, light from top-left. No characters, no animals, no insects, no people, no text, no letters, no frame, no border. Portrait 3:4, fill the whole image.
Scene: a blooming spring garden: tulips, cherry blossom branches, a bird house, fresh green grass, soft morning light.
```

### 309. Скин «Весенняя гусеница»: мастер (прикрепи caterpillar_master.png)
Сохрани как: `leg_spring_caterpillar_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a spring blossom caterpillar: fresh mint-green body with small white and yellow flower patterns on each segment, tiny leaf-shaped tips on the antennae.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


## Д. Слава музея (долгая цель, уровни 1–50) и жетоны ивентов

### 310. Табличка уровня славы (новый чат)
Сохрани как: `fame_plaque.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
One ornate golden museum plaque, front view, 1024x1024, filling 80%: a round laurel wreath around an EMPTY cream circle in the centre (a level number is drawn by the game), small burgundy ribbon at the bottom, soft shine.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 311. Медали ступеней славы (новый чат)
Сохрани как: `fame_medals.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 6 separate game icons on a 3x2 grid with wide magenta gaps, each icon centered in its cell, same size, same outline thickness and same light: bronze medal with a paintbrush, silver medal with a picture frame, gold medal with a beetle, platinum medal with a crown, diamond medal with a star, big golden trophy with laurel: Museum of the Year.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```

### 312. Жетоны ивентов (3 размера) (новый чат)
Сохрани как: `event_tokens.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 12 separate game icons on a 4x3 grid with wide magenta gaps, each icon centered in its cell, same size, same outline thickness and same light: snowflake token single, small pouch of snowflake tokens, chest of snowflake tokens, brush token single, small pouch of brush tokens, chest of brush tokens, dice token single, small pouch of dice tokens, chest of dice tokens, gear token single, small pouch of gear tokens, chest of gear tokens.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use pink or purple colors inside the character.
```


## Е. Новые залы (по одному в месяц, та же схема: сначала dusty, потом restored как правка)

### 313. Зал winter_garden: dusty (новый чат)
Сохрани как: `hall_winter_garden_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: a glass winter garden hall with tall arched windows, potted palms and a small fountain. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 314. Зал winter_garden: restored (прикрепи hall_winter_garden_dusty.png)
Сохрани как: `hall_winter_garden_restored.png`

```
Edit the attached image. Keep exactly the same room, camera, walls, furniture layout and empty wall areas. Make it fully restored: clean, polished, bright warm light, fresh paint, gold details shining, plants and small decorations, cobwebs and sheets removed. No people, no text.
```

### 315. Зал clock_room: dusty (новый чат)
Сохрани как: `hall_clock_room_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: a hall of antique clocks with a big astronomical clock, pendulums and brass gears on display. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 316. Зал clock_room: restored (прикрепи hall_clock_room_dusty.png)
Сохрани как: `hall_clock_room_restored.png`

```
Edit the attached image. Keep exactly the same room, camera, walls, furniture layout and empty wall areas. Make it fully restored: clean, polished, bright warm light, fresh paint, gold details shining, plants and small decorations, cobwebs and sheets removed. No people, no text.
```

### 317. Зал greenhouse: dusty (новый чат)
Сохрани как: `hall_greenhouse_dusty.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
Cozy museum hall interior, front view like a theatre stage, 1536x1024, with large plain empty wall areas ready for paintings. Theme: a spring greenhouse gallery with flower beds, painted botanical posters spots and a glass roof. State: dusty and neglected: cobwebs, furniture covered with sheets, cracked plaster, dim light. No people, no text.
```

### 318. Зал greenhouse: restored (прикрепи hall_greenhouse_dusty.png)
Сохрани как: `hall_greenhouse_restored.png`

```
Edit the attached image. Keep exactly the same room, camera, walls, furniture layout and empty wall areas. Make it fully restored: clean, polished, bright warm light, fresh paint, gold details shining, plants and small decorations, cobwebs and sheets removed. No people, no text.
```

## Ж. Новый вид экранов: фоны, наборы, медальоны (часть 13)
Фоны 319–323 без пурпурного фона (это картинки на весь экран). Всё остальное как обычно на #FF00FF. Каждый номер в новом чате, кроме 327.

### 319. Фон главного экрана (зал музея, вечер)
Сохрани как: `bg_home.png`

```
Portrait 1080x1920 (9:16) illustrated game screen background, NO outline needed on far objects, soft depth of field. The CENTRAL area (from 20% to 85% of the height, middle 80% of the width) must be calm and low-detail, slightly darker and blurred, because UI panels will sit on top. Interesting details only along the edges and corners. No characters, no bugs, no people, no UI, no text. Scene: a grand cozy museum main hall seen from the entrance at golden-hour evening: tall arched windows with warm sunset light rays on the left and right, rich burgundy walls with gold mouldings, polished herringbone parquet floor, a velvet rope and two marble busts in the lower corners, a crystal chandelier glow at the top. Saturated and inviting, not beige.
```

### 320. Фон магазина (лавка сокровищ)
Сохрани как: `bg_shop.png`

```
Portrait 1080x1920 (9:16) illustrated game screen background, NO outline needed on far objects, soft depth of field. The CENTRAL area (from 20% to 85% of the height, middle 80% of the width) must be calm and low-detail, slightly darker and blurred, because UI panels will sit on top. Interesting details only along the edges and corners. No characters, no bugs, no people, no UI, no text. Scene: a magical museum gift shop: deep emerald walls, glass display cabinets with sparkling gems and gold coins along the sides, hanging warm lanterns at the top, a curtain of burgundy velvet framing the top corners, treasure chests peeking from the bottom corners.
```

### 321. Фон коллекций (альбом и витрины)
Сохрани как: `bg_collections.png`

```
Portrait 1080x1920 (9:16) illustrated game screen background, NO outline needed on far objects, soft depth of field. The CENTRAL area (from 20% to 85% of the height, middle 80% of the width) must be calm and low-detail, slightly darker and blurred, because UI panels will sit on top. Interesting details only along the edges and corners. No characters, no bugs, no people, no UI, no text. Scene: a cozy collectors' cabinet room: deep sapphire-blue walls with gold star pattern, pinned butterfly and beetle display frames (no living bugs, just empty decorative frames with gold borders) along the left and right edges, an open antique album and a magnifying glass in the bottom corner, warm desk lamp light.
```

### 322. Фон «Сегодня» (утро, сад у музея)
Сохрани как: `bg_today.png`

```
Portrait 1080x1920 (9:16) illustrated game screen background, NO outline needed on far objects, soft depth of field. The CENTRAL area (from 20% to 85% of the height, middle 80% of the width) must be calm and low-detail, slightly darker and blurred, because UI panels will sit on top. Interesting details only along the edges and corners. No characters, no bugs, no people, no UI, no text. Scene: a sunny morning museum garden terrace: soft turquoise sky at the top, blooming flower bushes and a small fountain in the bottom corners, ivy on stone columns along the sides, warm sun glow in the top-left corner. Fresh and cheerful.
```

### 323. Фон профиля и настроек (кабинет куратора)
Сохрани как: `bg_office.png`

```
Portrait 1080x1920 (9:16) illustrated game screen background, NO outline needed on far objects, soft depth of field. The CENTRAL area (from 20% to 85% of the height, middle 80% of the width) must be calm and low-detail, slightly darker and blurred, because UI panels will sit on top. Interesting details only along the edges and corners. No characters, no bugs, no people, no UI, no text. Scene: a curator's cozy study: deep plum-purple wallpaper with subtle gold pattern, tall bookshelves along both sides, a globe and a brass telescope in the bottom corners, a round window with night sky and stars at the top, warm fireplace glow.
```

### 324. Монеты: 6 наборов
Сохрани как: `shop_coins_sheet.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood) plus rich jewel accents (emerald, sapphire, amethyst), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark. A sprite sheet, 3 columns x 2 rows, equal cells, one item per cell, centred, same scale feel, growing in size and richness from left to right, top to bottom: 1) small handful of gold coins, 2) stack of gold coins, 3) small leather pouch overflowing with coins, 4) big sack of coins, 5) open wooden chest full of coins, 6) huge treasure pile of coins with a golden crown and sparkles. Gold coins are plain round gold coins with a simple embossed beetle shape. BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject, no shadow on the background, no gradient, subject does not touch the edges.
```

### 325. Кристаллы: 6 наборов
Сохрани как: `shop_gems_sheet.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood) plus rich jewel accents (emerald, sapphire, amethyst), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark. A sprite sheet, 3 columns x 2 rows, equal cells, one item per cell, centred, growing in size and richness: 1) a few small pink-purple faceted gems, 2) a pile of gems, 3) a small velvet bag spilling gems, 4) a glass jar full of gems, 5) an ornate jewellery box full of gems, 6) a giant gem crystal cluster on a golden stand with sparkles. Gems are bright magenta-violet with white highlights (NOT pure #FF00FF, use #B03CFF to #E060FF). BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject, no shadow on the background, no gradient, subject does not touch the edges.
```

### 326. Иконки-медальоны для главного экрана (6 штук)
Сохрани как: `home_medallions_sheet.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood) plus rich jewel accents (emerald, sapphire, amethyst), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark. A sprite sheet, 3 columns x 2 rows, equal cells. Six round game buttons in ONE identical style: same size, same thick gold rim, same glossy coloured inner disc, a single simple object in the centre. 1) gift box on a sunny orange disc (daily reward), 2) piggy bank on a pink disc, 3) cloud with a star on a light-blue disc (dream), 4) flag with a trophy on a purple disc (events), 5) clipboard with a check mark on a green disc (tasks), 6) laurel medal on a red disc (fame). BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject, no shadow on the background, no gradient, subject does not touch the edges.
```

### 327. Ещё 6 медальонов в том же стиле (прикрепи home_medallions_sheet.png)
Сохрани как: `home_medallions_sheet2.png`

```
Using the attached image as the exact style reference (same rim, size, gloss, outline), draw a new sprite sheet 3 columns x 2 rows with six new round buttons: 1) shopping bag on a gold disc (shop), 2) crown on a deep red disc (VIP), 3) ticket on a teal disc (pass), 4) open book on a blue disc (album), 5) spinning wheel on an orange disc (wheel), 6) treasure chest on a brown disc (chest). No text. Solid flat pure magenta #FF00FF background, no shadow on it.
```

### 328. Большая рама для картины на главном экране
Сохрани как: `frame_home_big.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood) plus rich jewel accents (emerald, sapphire, amethyst), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark. One big ornate museum painting frame, front view, landscape 4:3 proportions, thick carved gold frame with corner rosettes and a small empty plaque bar at the bottom centre, a deep burgundy velvet mat inside. The INSIDE of the frame (the picture area) must be solid pure magenta #FF00FF (it will be replaced with a painting). BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject, no shadow on the background, no gradient, subject does not touch the edges.
```

### 329. Цветные панели-карточки (4 цвета, для 9-slice)
Сохрани как: `ui_panels_sheet.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood) plus rich jewel accents (emerald, sapphire, amethyst), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark. A sprite sheet, 2 columns x 2 rows, equal cells. Four identical rounded-rectangle UI card panels (about 3:2), each with a thick dark-brown outline, a 2-tone glossy fill (lighter top, darker bottom), a soft inner highlight line at the top edge, and simple matching corner ornaments. Colours: 1) golden-yellow, 2) sapphire blue, 3) amethyst purple, 4) emerald green. Edges straight and even so they can be stretched (9-slice). BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject, no shadow on the background, no gradient, subject does not touch the edges.
```

### 330. Рамы и пьедесталы для витрины (6 предметов)
Сохрани как: `showcase_frames_sheet.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood) plus rich jewel accents (emerald, sapphire, amethyst), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark. A sprite sheet, 3 columns x 2 rows, equal cells, one object per cell: 1) Faberge-style egg-shaped jewelled frame (gold, enamel blue, pearls) with empty magenta inside, 2) round frame held by two little cherub statues (stone, NO faces details — simple smooth heads), 3) aurora frame of glowing green-teal light ribbons around an empty magenta oval, 4) malachite green column pedestal with gold capital, 5) red velvet cushion on a gold pedestal, 6) glass dome on a wooden base. Empty insides are pure magenta. BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject, no shadow on the background, no gradient, subject does not touch the edges.
```

### 331. Иконки декора зала (лист 4x4)
Сохрани как: `decor_icons_sheet.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood) plus rich jewel accents (emerald, sapphire, amethyst), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark. A sprite sheet, 4 columns x 4 rows, equal cells, one small icon-like object per cell, same scale: 1) parquet floor tile, 2) wallpaper roll, 3) chandelier, 4) velvet bench, 5) hanging museum sign (blank), 6) wooden reception desk, 7) potted palm, 8) velvet rope with brass posts, 9) marble statue on plinth (abstract shape, no face), 10) small fountain, 11) arched window, 12) red ribbon bow, 13) marble column, 14) round patterned rug, 15) blank brass plaque, 16) brass lamp. BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject, no shadow on the background, no gradient, subject does not touch the edges.
```

### 332. Иконка обмена «кристаллы → монеты»
Сохрани как: `icon_exchange.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood) plus rich jewel accents (emerald, sapphire, amethyst), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark. One square game icon: a few violet gems on the left and a stack of gold coins on the right with a curved glossy green arrow from gems to coins. BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject, no shadow on the background, no gradient, subject does not touch the edges.
```

## З. Доделки после теста сборки 49 (часть 14)
339 без пурпурного фона. Остальные на #FF00FF. Каждый номер в новом чате.

### 333. Иконка «блёстки» (валюта коллекций)
Сохрани как: `icon_blestki.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood) plus rich jewel accents (emerald, sapphire, amethyst), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark. One square game currency icon: a small round crystal flask (like a perfume bottle) filled with glittering pink-and-gold sparkle dust, a few four-pointed sparkle stars floating above it, warm glow. Must read clearly at 24px. BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject, no shadow on the background, no gradient, subject does not touch the edges.
```

### 334. Иконки ивентов (лист 3x3)
Сохрани как: `event_icons_sheet.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood) plus rich jewel accents (emerald, sapphire, amethyst), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark. A sprite sheet, 3 columns x 3 rows, equal cells, nine round medallions in ONE identical style (same thick gold rim with rivets, same glossy coloured inner disc, one simple object in the centre): 1) racing flag with a stopwatch on a red disc (race), 2) small shovel and brush over sand on an orange disc (dig), 3) two dice on a teal disc (board), 4) three brass gears on a bronze disc (workshop), 5) open album with a star on a blue disc (album season), 6) golden ticket on a purple disc (pass), 7) snowflake with a tiny gift on an icy blue disc (winter), 8) heart with a ribbon on a pink disc (valentine), 9) calendar page with a clock on a green disc (upcoming). BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject, no shadow on the background, no gradient, subject does not touch the edges.
```

### 335. Заставка игры (загрузочный экран)
Сохрани как: `splash_bg.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark. Portrait 1080x1920 (9:16) splash screen illustration. A grand cozy museum hall at golden hour. In the lower half: a big ornate gold frame on an easel with a half-cleaned old painting (one half grimy and dark, the other half bright and clean), and five cute round bug restorers working on it: an ant with a tiny brush, a ladybug, a bee, a caterpillar and a scarab beetle, with buckets and sponges, sparkles where it is clean. The TOP 30% is calm (soft chandelier light, warm haze) and EMPTY for the game logo. Rich saturated colours, premium key-art look. No text.
```

### 336. Страница штампов: бланк и ячейка (2 предмета)
Сохрани как: `stamps_sheet.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood) plus rich jewel accents (emerald, sapphire, amethyst), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark. A sprite sheet, 2 columns x 1 row: 1) a vintage museum visitor passport page: cream paper with a decorative burgundy and gold border, subtle guilloche pattern, slightly worn corners, portrait 3:4, EMPTY inside; 2) one round empty stamp slot: a faint dashed circle printed on cream paper with tiny laurel marks around it. BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject, no shadow on the background, no gradient, subject does not touch the edges.
```

### 337. Штампы-печати (лист 4x2)
Сохрани как: `stamps_icons_sheet.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood) plus rich jewel accents (emerald, sapphire, amethyst), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark. A sprite sheet, 4 columns x 2 rows, eight round ink rubber-stamp imprints in different colours (burgundy, navy blue, emerald, violet, orange, teal, gold, crimson), each with a simple museum symbol inside a double ring: 1) column, 2) painting frame, 3) brush, 4) magnifier, 5) beetle silhouette, 6) star, 7) crown, 8) key. Slightly uneven ink texture like a real stamp. BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject, no shadow on the background, no gradient, subject does not touch the edges.
```

### 338. Полосы прогресса (лист)
Сохрани как: `progress_bars_sheet.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood) plus rich jewel accents (emerald, sapphire, amethyst), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark. A sprite sheet with 4 horizontal items stacked vertically, each wide and thin (about 8:1): 1) an EMPTY progress bar track: dark walnut wood groove with a gold rim and rounded ends, 2) a FILL bar: glossy emerald green liquid with a white highlight stripe, rounded ends, 3) a FILL bar: glossy golden honey, 4) a FILL bar: glossy violet. All four exactly the same length and height so the fills fit inside the track. BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject, no shadow on the background, no gradient, subject does not touch the edges.
```

### 339. Фон страницы гонки
Сохрани как: `bg_race.png`

```
Portrait 1080x1920 (9:16) illustrated game screen background, soft depth of field. The CENTRAL area (from 20% to 85% of the height, middle 80% of the width) must be calm and low-detail, slightly darker, because UI panels will sit on top. Interesting details only along the edges and corners. No characters, no UI, no text. Scene: a sunny garden race track for tiny bugs seen from above at an angle: a winding sand path with chequered start and finish flags in the corners, grass, flowers, mushrooms and pebbles along the edges, bunting flags strung across the top, a small wooden podium with 1-2-3 steps in the bottom corner. Bright, cheerful, saturated.
```

### 340. Занавес для экрана победы (2 половины)
Сохрани как: `win_curtains.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood) plus rich jewel accents (emerald, sapphire, amethyst), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark. A sprite sheet, 2 columns x 1 row: the LEFT and RIGHT halves of a theatre-style deep red velvet curtain with gold tassels and gold trim, each half tall portrait (about 1:3), gathered and tied back to the outer side, so together they frame an opening in the middle. BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject, no shadow on the background, no gradient, subject does not touch the edges.
```

### 341. Иконка вкладки «Рейтинг» (прикрепи иконку любой вкладки из ui_tabbar, если есть)
Сохрани как: `tab_rating.png`

```
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, walnut wood) plus rich jewel accents (emerald, sapphire, amethyst), glossy premium casual-game look like a top-grossing puzzle game, light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no numbers, no watermark. One square tab-bar icon: a small golden winners podium with steps 1-2-3 and a shiny trophy cup on the top step, same chunky style as other game tab icons. BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject, no shadow on the background, no gradient, subject does not touch the edges.
```

### 342. Иконка без коричневого края → `app_icon_v5.png`
Новый чат, прикрепи **только `app_icon_v4.png`**.

```
Edit this app icon. Keep the golden ornate frame, the half-cleaned Starry-Night-style painting and the cute orange beetle with the brush exactly as they are (same pose, same colours, same position). Change ONLY the dark maroon/brown background around the frame: replace it with the night sky of the painting continuing outward — deep saturated blue with soft swirling Van Gogh strokes and a few small glowing yellow stars, slightly lighter near the frame so the gold pops. The background must fill the whole square edge to edge with no border, no vignette, no dark corners, no text. Square 1024x1024, same art style.
```

### 343. Иконка: рама по форме иконки iOS → `app_icon_v5.png`
Новый чат, прикрепи **только `app_icon_v4.png`**.

```
Edit this app icon. Redraw the golden ornate frame so its OUTER edge is a rounded square (a "squircle" with large smoothly rounded corners, like an iPhone app icon shape) that touches all four edges of the image — the frame itself becomes the border of the icon. Keep the half-cleaned Starry-Night-style painting inside and the cute orange beetle with the brush exactly as they are (same pose, colours, position); the beetle may overlap the frame at the bottom right as before. Remove the dark maroon/brown background completely: the only area outside the frame is the four tiny corners, fill them with the same gold as the frame. No border, no vignette, no text. Square 1024x1024, same art style.
```

## Часть 15. Доделки после раунда 8 (11 дек)

Общий стиль для всех: warm antique museum casual game art, glossy, soft rim light, matching our gold-framed medallions, centered, no text, solid flat magenta #FF00FF background. Новый чат на каждую картинку (или один чат на 344–348, если держит стиль).

### 344. Клетка поля «стрелка вперёд» → `board_arrow.png`
```
A round carved stone medallion tile for a board game, top view, with a glossy 3D golden arrow pointing forward in sculpted relief, gem-like sheen, brass rim. Warm antique museum casual game art, glossy, soft rim light, centered, no text, solid flat magenta #FF00FF background. Square 1024x1024.
```
### 345. Клетка «назад» → `board_back.png`
```
A round carved stone medallion tile for a board game, top view, with a curved glossy bronze arrow looping backwards, slightly cracked stone, warning tone, brass rim. Warm antique museum casual game art, glossy, soft rim light, centered, no text, solid flat magenta #FF00FF background. Square 1024x1024.
```
### 346. Клетка «сюрприз» → `board_mystery.png`
```
A round carved stone medallion tile for a board game, top view, with a glowing purple-and-gold question-mark gem resting on a small velvet cushion, sparkles, brass rim. Warm antique museum casual game art, glossy, soft rim light, centered, no text, solid flat magenta #FF00FF background. Square 1024x1024.
```
### 347. Клетка «x2» → `board_double.png`
```
A round carved stone medallion tile for a board game, top view, with two stacked glossy ivory dice and a small golden ribbon, lightning sparkles, brass rim. Warm antique museum casual game art, glossy, soft rim light, centered, no text, solid flat magenta #FF00FF background. Square 1024x1024.
```
### 348. Клетка «ловушка» → `board_trap.png`
```
A round carved stone medallion tile for a board game, top view, with a cracked floor and a little puff of museum dust over a spilled coin pouch, clearly a hazard, brass rim. Warm antique museum casual game art, glossy, soft rim light, centered, no text, solid flat magenta #FF00FF background. Square 1024x1024.
```
### 349. Ячейка верстака → `merge_cell_socket.png`
```
A single square recessed dark-walnut workbench socket seen from the top, dusty corners, soft inner shadow, seamless edges, game UI cell. Warm antique museum casual game art, glossy, soft rim light, centered, no text, solid flat magenta #FF00FF background. Square 1024x1024.
```
### 350. Набор «помощь» для магазина → `ui_bundle_rescue.png`
```
A small open treasure satchel spilling a glossy ladybug in a glass jar, a magnifying glass and a glowing red heart with an infinity sign. Warm antique museum casual game art, glossy, soft rim light, centered, no text, solid flat magenta #FF00FF background. Square 1024x1024.
```
### 351. Набор «альбом» для магазина → `ui_bundle_album.png`
```
A fan of three sealed purple card packs with a golden joker card on top, sparkles. Warm antique museum casual game art, glossy, soft rim light, centered, no text, solid flat magenta #FF00FF background. Square 1024x1024.
```
### 352. Печать «?» на грязном фрагменте → `seal_unknown.png`
```
A round red wax seal with a gold embossed question mark. Warm antique museum casual game art, glossy, soft rim light, centered, no text other than the question mark, solid flat magenta #FF00FF background. Square 1024x1024.
```
### 353. Лента «Восстановлено» → `ribbon_restored.png`
```
A short horizontal gold-and-burgundy ribbon banner with small sparkle stars at both ends, empty (no text), game UI. Warm antique museum casual game art, glossy, soft rim light, centered, solid flat magenta #FF00FF background. Wide 1536x256.
```
### 354. Значок «грязь» для полосы клеток → `ui_icon_grime.png`
```
A round gold-framed medallion showing a small square tile of dark sooty grime with a tiny sparkle of clean canvas peeking at one corner. Warm antique museum casual game art, glossy, soft rim light, centered, no text, solid flat magenta #FF00FF background. Square 1024x1024.
```
### 355. Иконки для настроек: копировать, удалить, письмо → `ui_icons_misc_sheet.png`
```
A sheet of 3 game UI icons in one row with wide magenta gaps: 1) two overlapping cream parchment cards with a gold corner clip, 2) a small antique brass waste bin with the lid ajar and a crumpled paper ball, 3) a parchment envelope with a red wax seal stamped with a beetle. Warm antique museum casual game art, glossy, soft rim light, no text, solid flat magenta #FF00FF background. Wide 1536x512.
```
### 356. Ещё 4 медали достижений → `medals_extra_sheet.png` (прикрепи medal_trophy.png как образец)
```
Using the attached medal as the exact style reference (same gold medal shape and burgundy ribbon), draw a sheet of 4 medals in one row with wide magenta gaps, centred on: 1) a quill pen, 2) a sun, 3) a key, 4) a bell. Same size and style, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```

## Часть 16. «Теплица» (11 дек, docs/16-greenhouse.md)

Общий стиль для всех: warm antique museum casual game art, glossy, soft rim light, matching our gold-framed medallions, centered, no text, solid flat magenta #FF00FF background (кроме фона 357). Листы режем `python3 tools/cut_sheet.py <лист>.png BugRestorers/Resources/UIArt <имена через запятую>` в порядке слева направо. Код подхватывает файлы по именам автоматически (`UIKitArt.has`), до этого рисует градиентные заглушки.

### 357. Фон теплицы → `bg_greenhouse.jpg`
```
Vertical mobile game background, interior of a Victorian glass greenhouse wing of an old museum: wrought-iron arches painted cream and gold, glass roof panes with warm morning sunlight beams, hanging ferns and ivy at the top corners, terracotta tiles on the floor, soft blurred potted palms at the sides, the central area calm and slightly darker so a 3x3 grid of flower pots reads on top. Warm antique museum casual game art, glossy, soft rim light, painterly, no text, no characters. Portrait 1080x1920.
```
### 358. Медальон на главной → `med_greenhouse.png`
```
A round gold-framed medallion icon showing a tiny glass greenhouse with a curved roof, a blooming pink flower and a small ladybug inside, warm glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Square 1024x1024.
```
### 359. Горшки: пустой и «готово» → `gh_pots_sheet.png` → `gh_pot`, `gh_pot_ready`
```
A sheet of 2 terracotta flower pots side by side with wide magenta gaps, front view, slightly from above, filled with dark rich soil: 1) a plain glossy terracotta pot with a thin gold rim, 2) the same pot with a glowing golden rim and a few gold sparkles (ready to harvest). Same size, same perspective, no plants. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x1024.
```
### 360. Растение «daisy», 4 стадии → `gh_daisy_sheet.png` → `gh_daisy_1`, `gh_daisy_2`, `gh_daisy_3`, `gh_daisy_4`
```
A sheet of 4 growth stages of a white daisy with a golden centre in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 361. Растение «cornflower», 4 стадии → `gh_cornflower_sheet.png` → `gh_cornflower_1`, `gh_cornflower_2`, `gh_cornflower_3`, `gh_cornflower_4`
```
A sheet of 4 growth stages of a bright blue cornflower in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 362. Растение «clover», 4 стадии → `gh_clover_sheet.png` → `gh_clover_1`, `gh_clover_2`, `gh_clover_3`, `gh_clover_4`
```
A sheet of 4 growth stages of a pink clover flower head with trefoil leaves in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 363. Растение «bellflower», 4 стадии → `gh_bellflower_sheet.png` → `gh_bellflower_1`, `gh_bellflower_2`, `gh_bellflower_3`, `gh_bellflower_4`
```
A sheet of 4 growth stages of a violet bellflower with nodding bells in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 364. Растение «poppy», 4 стадии → `gh_poppy_sheet.png` → `gh_poppy_1`, `gh_poppy_2`, `gh_poppy_3`, `gh_poppy_4`
```
A sheet of 4 growth stages of a scarlet red poppy with a black centre in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 365. Растение «dandelion», 4 стадии → `gh_dandelion_sheet.png` → `gh_dandelion_1`, `gh_dandelion_2`, `gh_dandelion_3`, `gh_dandelion_4`
```
A sheet of 4 growth stages of a yellow dandelion (last stage: fluffy white seed clock) in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 366. Растение «forgetmenot», 4 стадии → `gh_forgetmenot_sheet.png` → `gh_forgetmenot_1`, `gh_forgetmenot_2`, `gh_forgetmenot_3`, `gh_forgetmenot_4`
```
A sheet of 4 growth stages of a cluster of tiny sky-blue forget-me-nots with yellow eyes in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 367. Растение «buttercup», 4 стадии → `gh_buttercup_sheet.png` → `gh_buttercup_1`, `gh_buttercup_2`, `gh_buttercup_3`, `gh_buttercup_4`
```
A sheet of 4 growth stages of a glossy golden buttercup in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 368. Растение «tulip», 4 стадии → `gh_tulip_sheet.png` → `gh_tulip_1`, `gh_tulip_2`, `gh_tulip_3`, `gh_tulip_4`
```
A sheet of 4 growth stages of a coral-pink tulip in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 369. Растение «rose», 4 стадии → `gh_rose_sheet.png` → `gh_rose_1`, `gh_rose_2`, `gh_rose_3`, `gh_rose_4`
```
A sheet of 4 growth stages of a deep red garden rose in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 370. Растение «peony», 4 стадии → `gh_peony_sheet.png` → `gh_peony_1`, `gh_peony_2`, `gh_peony_3`, `gh_peony_4`
```
A sheet of 4 growth stages of a lush pale-pink peony in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 371. Растение «lavender», 4 стадии → `gh_lavender_sheet.png` → `gh_lavender_1`, `gh_lavender_2`, `gh_lavender_3`, `gh_lavender_4`
```
A sheet of 4 growth stages of purple lavender spikes in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 372. Растение «sunflower», 4 стадии → `gh_sunflower_sheet.png` → `gh_sunflower_1`, `gh_sunflower_2`, `gh_sunflower_3`, `gh_sunflower_4`
```
A sheet of 4 growth stages of a big sunflower with a brown centre in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 373. Растение «iris», 4 стадии → `gh_iris_sheet.png` → `gh_iris_1`, `gh_iris_2`, `gh_iris_3`, `gh_iris_4`
```
A sheet of 4 growth stages of an indigo iris with a yellow beard in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 374. Растение «lily», 4 стадии → `gh_lily_sheet.png` → `gh_lily_1`, `gh_lily_2`, `gh_lily_3`, `gh_lily_4`
```
A sheet of 4 growth stages of a cream-white lily with orange stamens in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 375. Растение «hyacinth», 4 стадии → `gh_hyacinth_sheet.png` → `gh_hyacinth_1`, `gh_hyacinth_2`, `gh_hyacinth_3`, `gh_hyacinth_4`
```
A sheet of 4 growth stages of a lilac hyacinth spike in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 376. Растение «camellia», 4 стадии → `gh_camellia_sheet.png` → `gh_camellia_1`, `gh_camellia_2`, `gh_camellia_3`, `gh_camellia_4`
```
A sheet of 4 growth stages of a red camellia with a golden centre in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 377. Растение «fuchsia», 4 стадии → `gh_fuchsia_sheet.png` → `gh_fuchsia_1`, `gh_fuchsia_2`, `gh_fuchsia_3`, `gh_fuchsia_4`
```
A sheet of 4 growth stages of a magenta-and-purple hanging fuchsia (keep it clearly separated from the magenta background with a thin dark outline) in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 378. Растение «hibiscus», 4 стадии → `gh_hibiscus_sheet.png` → `gh_hibiscus_1`, `gh_hibiscus_2`, `gh_hibiscus_3`, `gh_hibiscus_4`
```
A sheet of 4 growth stages of an orange-red hibiscus with a long stamen in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 379. Растение «gardenia», 4 стадии → `gh_gardenia_sheet.png` → `gh_gardenia_1`, `gh_gardenia_2`, `gh_gardenia_3`, `gh_gardenia_4`
```
A sheet of 4 growth stages of an ivory gardenia in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 380. Растение «passionflower», 4 стадии → `gh_passionflower_sheet.png` → `gh_passionflower_1`, `gh_passionflower_2`, `gh_passionflower_3`, `gh_passionflower_4`
```
A sheet of 4 growth stages of a violet passionflower with green filaments in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 381. Растение «magnolia», 4 стадии → `gh_magnolia_sheet.png` → `gh_magnolia_1`, `gh_magnolia_2`, `gh_magnolia_3`, `gh_magnolia_4`
```
A sheet of 4 growth stages of a blush-pink magnolia on a small branch in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 382. Растение «jasmine», 4 стадии → `gh_jasmine_sheet.png` → `gh_jasmine_1`, `gh_jasmine_2`, `gh_jasmine_3`, `gh_jasmine_4`
```
A sheet of 4 growth stages of a sprig of white jasmine stars in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 383. Растение «begonia», 4 стадии → `gh_begonia_sheet.png` → `gh_begonia_1`, `gh_begonia_2`, `gh_begonia_3`, `gh_begonia_4`
```
A sheet of 4 growth stages of a coral begonia cluster in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 384. Растение «orchid», 4 стадии → `gh_orchid_sheet.png` → `gh_orchid_1`, `gh_orchid_2`, `gh_orchid_3`, `gh_orchid_4`
```
A sheet of 4 growth stages of a lilac phalaenopsis orchid in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 385. Растение «strelitzia», 4 стадии → `gh_strelitzia_sheet.png` → `gh_strelitzia_1`, `gh_strelitzia_2`, `gh_strelitzia_3`, `gh_strelitzia_4`
```
A sheet of 4 growth stages of an orange-and-blue bird of paradise flower in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 386. Растение «lotus», 4 стадии → `gh_lotus_sheet.png` → `gh_lotus_1`, `gh_lotus_2`, `gh_lotus_3`, `gh_lotus_4`
```
A sheet of 4 growth stages of a pink lotus on a lily pad in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 387. Растение «anthurium», 4 стадии → `gh_anthurium_sheet.png` → `gh_anthurium_1`, `gh_anthurium_2`, `gh_anthurium_3`, `gh_anthurium_4`
```
A sheet of 4 growth stages of a glossy red anthurium heart with a cream spadix in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 388. Растение «bromeliad», 4 стадии → `gh_bromeliad_sheet.png` → `gh_bromeliad_1`, `gh_bromeliad_2`, `gh_bromeliad_3`, `gh_bromeliad_4`
```
A sheet of 4 growth stages of a pink-red bromeliad rosette in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 389. Растение «plumeria», 4 стадии → `gh_plumeria_sheet.png` → `gh_plumeria_1`, `gh_plumeria_2`, `gh_plumeria_3`, `gh_plumeria_4`
```
A sheet of 4 growth stages of a white-and-yellow plumeria cluster in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 390. Растение «heliconia», 4 стадии → `gh_heliconia_sheet.png` → `gh_heliconia_1`, `gh_heliconia_2`, `gh_heliconia_3`, `gh_heliconia_4`
```
A sheet of 4 growth stages of a red-and-yellow hanging heliconia in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 391. Растение «protea», 4 стадии → `gh_protea_sheet.png` → `gh_protea_1`, `gh_protea_2`, `gh_protea_3`, `gh_protea_4`
```
A sheet of 4 growth stages of a pink king protea in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 392. Растение «moonflower», 4 стадии → `gh_moonflower_sheet.png` → `gh_moonflower_1`, `gh_moonflower_2`, `gh_moonflower_3`, `gh_moonflower_4`
```
A sheet of 4 growth stages of a glowing pale-blue moonflower with soft silver light in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 393. Растение «starlily», 4 стадии → `gh_starlily_sheet.png` → `gh_starlily_1`, `gh_starlily_2`, `gh_starlily_3`, `gh_starlily_4`
```
A sheet of 4 growth stages of a golden lily with a star-shaped glow and tiny sparkles in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 394. Растение «crystalrose», 4 стадии → `gh_crystalrose_sheet.png` → `gh_crystalrose_1`, `gh_crystalrose_2`, `gh_crystalrose_3`, `gh_crystalrose_4`
```
A sheet of 4 growth stages of a translucent crystal-blue rose with facets in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 395. Растение «fernflower», 4 стадии → `gh_fernflower_sheet.png` → `gh_fernflower_1`, `gh_fernflower_2`, `gh_fernflower_3`, `gh_fernflower_4`
```
A sheet of 4 growth stages of a legendary fiery fern flower glowing orange in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 396. Растение «goldlotus», 4 стадии → `gh_goldlotus_sheet.png` → `gh_goldlotus_1`, `gh_goldlotus_2`, `gh_goldlotus_3`, `gh_goldlotus_4`
```
A sheet of 4 growth stages of a lotus of polished gold in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 397. Растение «dragonorchid», 4 стадии → `gh_dragonorchid_sheet.png` → `gh_dragonorchid_1`, `gh_dragonorchid_2`, `gh_dragonorchid_3`, `gh_dragonorchid_4`
```
A sheet of 4 growth stages of a dark-red orchid shaped like a dragon head, amber glow in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 398. Растение «aurora», 4 стадии → `gh_aurora_sheet.png` → `gh_aurora_1`, `gh_aurora_2`, `gh_aurora_3`, `gh_aurora_4`
```
A sheet of 4 growth stages of a flower whose petals shimmer green-violet like the northern lights in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 399. Растение «queenofnight», 4 стадии → `gh_queenofnight_sheet.png` → `gh_queenofnight_1`, `gh_queenofnight_2`, `gh_queenofnight_3`, `gh_queenofnight_4`
```
A sheet of 4 growth stages of a large white night-blooming cactus flower with a soft violet glow in one row with wide magenta gaps, each a separate plant WITHOUT a pot, standing on an invisible ground line at the bottom, same scale: 1) a tiny green sprout with two leaves, 2) a young stem with leaves and a closed bud, 3) a half-open flower, 4) the flower in full bloom, lush and glossy, with a soft golden glow. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2048x512.
```
### 400. Пакетики семян по разделам → `gh_seeds_sheet.png` → `gh_seed_t1` … `gh_seed_t5`
```
A sheet of 5 small paper seed packets in one row with wide magenta gaps, vintage botanical style with a blank label area: 1) green meadow packet with a daisy sketch, 2) pink garden packet with a rose sketch, 3) orange orangery packet with a camellia sketch, 4) teal tropics packet with an orchid sketch, 5) deep purple legendary packet with gold foil edges and a glowing star flower sketch. No letters. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 2560x512.
```
### 401. Лейка → `gh_watering_can.png`
```
An antique copper-and-brass watering can with a rose spout, tilted slightly forward, glossy highlights, a few glittering water drops falling from the spout. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Square 1024x1024.
```
### 402. Иконки: нектар, лепесток, семечко дня → `gh_icons_sheet.png` → `gh_icon_nectar`, `gh_icon_petal`, `gh_seed_gift`
```
A sheet of 3 game currency icons in one row with wide magenta gaps: 1) a small glass drop-shaped vial of glowing golden nectar with a cork, 2) a single glossy pink rose petal with a dewdrop, 3) a tiny burlap seed pouch tied with a red ribbon and a gift tag shape, one golden seed peeking out. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Wide 1536x512.
```
### 403. Книга гербария → `gh_herbarium_book.png`
```
A thick antique herbarium book with a green leather cover, gold corner fittings and a pressed flower embossed on the cover, a ribbon bookmark. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Square 1024x1024.
```
### 404. Страница гербария → `gh_herbarium_page.png`
```
A blank aged parchment page of an antique herbarium, landscape, faint pencil grid of 4 x 2 rounded frames for pressed flowers, delicate vine ornaments in the corners, soft vignette, flat even lighting so content reads on top. No text. Landscape 1536x1024, fill the whole image (no magenta).
```
### 405. Жук-гость у редкого цветка → `gh_visitor_bug.png`
```
A cute little iridescent beetle with open translucent wings in flight, gold and emerald shell, big friendly eyes, matching our bug heroes. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Square 1024x1024.
```
### 406. Медальон финальной награды (тепличная пчёлка) → `gh_bee_medallion.png`
```
A round gold-framed medallion with a cute fluffy bee wearing a tiny wreath of pink flowers, green-and-pink tones, sparkles, legendary reward feel. Warm antique museum casual game art, glossy, soft rim light. NO frames, NO circles, NO medallions, NO borders, NO rings around the plants: just the bare plants floating on the background, no text, solid flat magenta #FF00FF background. Square 1024x1024.
```

## Часть 17. Лига, золотая божья коровка, поле, картины (407–415)

### 407. Эмблемы лиг (5 шт. одним листом) → `league_sheet.png` → `league_bronze`, `league_silver`, `league_gold`, `league_ruby`, `league_diamond`
```
A sheet of 5 league emblems in a row, evenly spaced: 1) bronze shield with laurel wreath, small beetle crest, one bronze star; 2) polished silver shield, laurel wreath, beetle crest, two silver stars; 3) ornate gold shield, laurel wreath, beetle crest, three gold stars, small crown; 4) gold-framed shield inset with a large faceted deep-red ruby, laurel wreath, beetle crest, crown; 5) gold-framed shield with a big sparkling ice-blue diamond, laurel wreath, beetle crest, jeweled crown, sparkles. Warm antique museum casual game art, glossy, soft rim light, matching gold-framed medallions. Centered, isolated on a solid magenta #FF00FF background for cutting, no text.
```

### 408. Стрелки лиги → `league_arrows.png` → `league_up`, `league_down`
```
Two small glossy round badges side by side: a green upward arrow badge with a gold rim, and a red downward arrow badge with a gold rim. Warm antique museum casual game art, glossy, soft rim light, matching gold-framed medallions. Centered, isolated on a solid magenta #FF00FF background for cutting, no text.
```

### 409. Золотая божья коровка (награда 100-го круга) → `leg_golden_ladybug_master.png`
```
A legendary golden ladybug restorer bug, side view like our other bug sprites: solid polished gold shell with six raised dice-pip spots in deep amber enamel, tiny gold filigree edge, black glossy head with sparkling eyes, jeweled antenna tips, cute proud pose, six thin legs. Warm antique museum casual game art, glossy, soft rim light, matching gold-framed medallions. Centered, isolated on a solid magenta #FF00FF background for cutting, no text.
```

### 410. Иконка грязи для поля → `it_grime.png`
```
A small glossy clump of museum grime (moss, mould, dust) on a gilded square plaque with a restorer's brush leaning on it. Warm antique museum casual game art, glossy, soft rim light, matching gold-framed medallions. Centered, isolated on a solid magenta #FF00FF background for cutting, no text.
```

### 411. Леса для закрытой четверти картины → `ui_scaffold_quarter.png`
```
Wooden restoration scaffolding: two poles, two planks, a paint pot and a cream canvas drape hanging from the top right corner, square composition, front view. Warm antique museum casual game art, glossy, soft rim light, matching gold-framed medallions. Centered, isolated on a solid magenta #FF00FF background for cutting, no text.
```

### 412. Рама под тканью → `ui_draped_frame.png`
```
A small ornate gilded picture frame covered by a cream linen cloth tied with a red cord and gold tassel, square, front view. Warm antique museum casual game art, glossy, soft rim light, matching gold-framed medallions. Centered, isolated on a solid magenta #FF00FF background for cutting, no text.
```

### 413. Золотой блик зала → `hall_glint_gold.png`
```
A single four-point golden sparkle star with a soft warm halo. Warm antique museum casual game art, glossy, soft rim light, matching gold-framed medallions. Centered, isolated on a solid magenta #FF00FF background for cutting, no text.
```

### 414. Лента «Круг пройден» → `board_reward_ribbon.png`
```
A short red silk ribbon banner with gold trim for a headline, empty centre. Warm antique museum casual game art, glossy, soft rim light, matching gold-framed medallions. Centered, isolated on a solid magenta #FF00FF background for cutting, no text.
```

### 415. Золотой обод клетки поля → `board_rim_gold.png`
```
A round ornate gold medallion rim ring, hollow transparent centre, sparkle highlights. Warm antique museum casual game art, glossy, soft rim light, matching gold-framed medallions. Centered, isolated on a solid magenta #FF00FF background for cutting, no text.
```

### 416. Мягкое сияние под товаром (замена лучей) → `ui_item_halo.png`
Новый чат, без вложений.
```
Game UI asset, cozy hand-painted storybook style matching a warm museum-restoration mobile game. A ROUND magical glow medallion to sit BEHIND a product icon in a shop: a soft warm golden-cream radial light in the centre, a thin delicate ring of tiny sparkling motes and a few soft four-pointed twinkles orbiting it, faint curved light petals (like a gentle blooming halo, NOT straight sun rays), everything fading smoothly to fully transparent toward the edge so it has no visible border or square corners. Perfectly centred, circular, symmetric. No object in the middle (the middle stays an empty soft glow). No text, no frame, no circle outline, no box. Solid flat magenta #FF00FF background around it. Square 1024x1024.
```

## Часть 20. Золотой зал: отделка видна в зале (Dec 11)

### 417. Парадная лестница → `golden_staircase.png`
Новый чат, без вложений.
```
Game art asset, cozy hand-painted storybook style matching a warm museum-restoration mobile game (glossy, soft rim light, warm gold and burgundy palette). A grand curved marble staircase with gilded balusters and a red velvet runner carpet, seen from the front at a slight 3/4 angle, as a standalone object to place in the back-left corner of a baroque palace hall. No walls, no floor around it, no people. No text, no frame. Solid flat magenta #FF00FF background. Square 1024x1024.
```
### 418. Струнный квартет жуков → `golden_quartet.png`
Новый чат, приложи `ant_master.png` и `longhorn_master.png` как образец стиля жуков.
```
Same cute cartoon bug style as the attached characters. Four small bug musicians playing a string quartet side by side on a low gilded platform: an ant with a violin, a longhorn beetle with a viola, a ladybug with a cello, a bee with a second violin; elegant tiny bow ties, sheet-music stands, happy concentrated faces. Front view, all on one ground line. No text, no frame, no background scenery. Solid flat magenta #FF00FF background. Wide 1536x768.
```
### 419. Потолочная фреска → `golden_fresco.png`
Новый чат, без вложений.
```
Game art asset, cozy hand-painted storybook style, warm museum palette. A wide oval baroque ceiling fresco viewed straight from below: a soft sky with pink-gold clouds and a few tiny flying cherub-like bees and butterflies, framed by an ornate gilded oval molding. Only the fresco with its gold frame, nothing outside it. No text. Solid flat magenta #FF00FF background around the oval. Wide 1536x768.
```
### 420. Бархатные банкетки → `golden_benches.png`
Новый чат, без вложений.
```
Game art asset, cozy hand-painted storybook style, warm museum palette. A pair of elegant baroque museum benches with tufted burgundy velvet seats and gilded carved legs, plus two brass stanchions with a red velvet rope between them, arranged in one row on an invisible ground line, front view, same scale. No floor, no walls, no text. Solid flat magenta #FF00FF background. Wide 1536x768.
```

## Часть 21. Раунд 11: паки, фон уровня, баннер штампов (Dec 11)

### 421. Паки карт в высоком разрешении → `ui_packs_hd.png` → `ui_pack_purple`, `ui_pack_purple_open`, `ui_pack_gold`, `ui_pack_gold_open`
```
A sheet of 4 collectible card packs in one row with wide magenta gaps, same size and angle, front view, tall foil booster packs with a cute beetle restorer emblem and ornate museum filigree: 1) a sealed purple-violet foil pack, 2) the same purple pack torn open at the top with golden light and sparkles bursting out, 3) a sealed rich gold foil pack, 4) the same gold pack torn open with bright light bursting out. Glossy, crisp edges, soft rim light, warm antique museum casual game art. NO frames, NO circles, NO borders, no text, solid flat magenta #FF00FF background. Very high resolution, 2048x768.
```
### 422. Фон уровня (мастерская реставратора) → `bg_game.png`
```
Vertical game background for a puzzle board screen: a cosy restorer's workshop inside an old museum, seen from above at a slight angle: a big warm wooden workbench filling the middle (empty centre area where the puzzle board will sit), around the edges brushes in jars, paint tubes, a magnifying glass, a small oil lamp glowing, rolled canvases, tiny tools, soft warm lamp light in the centre and a gentle dark vignette at the edges. Rich but calm colours (warm wood, cream, muted burgundy, gold), low detail in the centre so the board stays readable. No characters, no text. Warm antique museum casual game art. Portrait 1290x2796.
```
### 423. Баннер карточки «Штампы» → `banner_stamps.png`
```
Wide event banner: an open antique stamp album on a burgundy velvet table, pages filled with colourful round museum postage stamps featuring cute beetles, paintings and vases, a brass rubber stamp with a wooden handle and a red ink pad beside it, a few loose stamps flying with sparkles, warm golden light. Glossy warm antique museum casual game art, rich colours, no text, no frame. Landscape 1536x640.
```

## Часть 22. Недостающие иконки вместо системных (Dec 11)

Порядок в сетке = порядок имён. Прикрепляй к чату `ui_sheet_boosters.png` (107) как образец стиля.

### 424. Иконки действий → `ui_sheet_actions.png` → ic_retry, ic_share, ic_exit, ui_round_pause, ui_round_plus, gh_icon_water, ic_hammer, ui_hand_pointer, ic_info, ic_combo, ic_warning, ic_outfit, ic_joker, ic_party, ic_magic, ic_camera
```
STYLE: exactly the same style as the attached icon sheet: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 16 separate game UI icons on a 4x4 grid with wide magenta gaps, each icon centered in its cell, same size and same light: 1) a golden circular "retry" arrow, 2) a parchment envelope with a golden arrow going out (share), 3) a small wooden museum door half open (exit), 4) a round gold button with a pause sign, 5) a round green button with a plus sign, 6) a single blue water drop, 7) a small wooden restorer's hammer, 8) a cartoon white-gloved hand with the index finger pointing up, 9) a round blue medallion with a white "i" shape, 10) a yellow lightning bolt, 11) a yellow warning sign plate with an exclamation mark, 12) a tiny beetle costume (a little coat on a hanger), 13) two theatre masks, 14) a party popper with confetti, 15) a magic paintbrush with golden sparkles, 16) a vintage brass camera.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the icons. No gradient, no floor, no shadow on the background. NO frames, NO circles around the icons (except icons 4, 5, 9 which are round buttons themselves).
```

### 425. Звёзды и награды → `ui_sheet_stars.png` → ic_tap, ic_mercy, it_pack_empty, ui_star_half, ui_star_gone, ui_star_rarity_1, ui_star_rarity_2, ui_star_rarity_3, ui_star_rarity_4, ui_star_rarity_5, it_booster_random, it_card, gh_icon_seed
```
STYLE: exactly the same style as the attached icon sheet: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no eyes, no mouths. No text, no letters, no watermark.
A sheet of 13 separate game UI icons on a 4x4 grid with wide magenta gaps (last row has one icon), each icon centered in its cell, same size and same light: 1) a white-gloved cartoon finger tapping with small tap rings, 2) a white-gloved open palm raised (stop), 3) an empty open card pack wrapper, 4) a star half gold and half grey, 5) a grey cracked star, 6) a grey-silver star, 7) a green star, 8) a blue star, 9) a purple star, 10) a gold star with a sparkle, 11) a gift box with a big question mark shape made of ribbon, 12) one face-down collectible card with a gold back pattern, 13) a single big seed sprouting a tiny green leaf.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the icons. No gradient, no floor, no shadow on the background. NO frames, NO circles around the icons.
```

### 426. Последние иконки → `ui_sheet_last.png` → mech_sleep, mech_double, mech_crumbs, mech_mold, mech_hard, mech_arrow, it_no_ads, ev_double, decor_icon_floor, decor_icon_rug, ui_arrow_small, ui_avatar_unknown
```
STYLE: exactly the same style as the attached icon sheet: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. Objects are plain objects: NO faces, no mouths. No text, no letters, no watermark.
A sheet of 12 separate game UI icons on a 4x3 grid with wide magenta gaps, each icon centered in its cell, same size and same light: 1) a small blue sleeping cap with three little "z"-shaped puffs of cloud, 2) two stacked square tiles, one slightly offset on top of the other, 3) a small pile of brown biscuit crumbs, 4) a fuzzy green mold spot with tiny spores, 5) a grey stone block with cracks, 6) a thick golden arrow pointing down, 7) a TV-like film clapperboard crossed by a red prohibition circle (no ads), 8) two golden cards fanned with a "x2" sparkle shape (no digits, just two overlapping glowing cards), 9) a small square of checkered marble floor tiles, 10) a rolled-out burgundy carpet with gold tassels, 11) a small golden chevron arrow pointing right, 12) a round cream medallion with a soft grey silhouette of a cute beetle (unknown character).
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the icons. No gradient, no floor, no shadow on the background. NO frames, NO circles around the icons (except icon 12, which is a medallion itself).
```

## Часть 23. Живые платные жуки: частицы и ауры скинов (427–443, Dec 19)

Игорь: анимация платных жуков выглядела плохо, потому что эффекты (шестерёнки, пламя, бриллианты, завитки, стрелки часов) рисовались кодом поверх арта. Код теперь двигает только сам арт (дыхание, покачивание, блик, мягкое свечение, прыжок у легендарных), а частицы на поле сделаны из нарисованной искорки кита, окрашенной в палитру скина. Эти картинки делают каждого легендарного жука узнаваемым: игра подхватывает их сама, когда файл появится в `UIArt`.

Как собрать: сохранить ответ Gemini в `art/raw/<имя>.png` и запустить `python3 -I tools/build_skin_fx.py` (частицы на маджента-фоне вырезаются, ауры на чёрном фоне получают прозрачность по яркости).

Каждый промт: новый чат, приложить мастер-арт этого жука (`BugRestorers/Resources/Sprites/<id>_master.png`) как образец стиля.

**Частицы скинов (укус, след, финальный салют): маленький предмет на маджента-фоне**

### 427. Частица: Звёздный муравей → `fx_leg_starry_ant_bit.png`
Приложи `leg_starry_ant_master.png`.
```
Match the attached reference exactly: same hand-painted cozy mobile-game style, same palette, same outline weight, same soft cel shading and glossy highlight as this bug character. Draw only a single small game particle that belongs to this character: one small curl of thick swirling night-sky brushstrokes in deep cobalt and ultramarine blue with a tiny glowing lemon-yellow star in its centre, like a single dab cut out of a starry-night oil painting, visible impasto paint texture. The object alone, centred, filling about 70% of the square, light from the top-left. No bug, no character, no face. No frames, no circles, no borders, no ring, no medallion, no badge behind it, no shadow on the background, no text. Solid flat pure magenta #FF00FF background everywhere around it, and no magenta or hot pink inside the object. Square 512x512.
```

### 428. Частица: Заводной усач → `fx_leg_clockwork_longhorn_bit.png`
Приложи `leg_clockwork_longhorn_master.png`.
```
Match the attached reference exactly: same hand-painted cozy mobile-game style, same palette, same outline weight, same soft cel shading and glossy highlight as this bug character. Draw only a single small game particle that belongs to this character: one small polished brass clockwork gear cog with eight rounded teeth, tiny rivets and a warm golden highlight, slightly tilted, a little bit of patina in the grooves. The object alone, centred, filling about 70% of the square, light from the top-left. No bug, no character, no face. No frames, no circles, no borders, no ring, no medallion, no badge behind it, no shadow on the background, no text. Solid flat pure magenta #FF00FF background everywhere around it, and no magenta or hot pink inside the object. Square 512x512.
```

### 429. Частица: Хрустальная стрекоза → `fx_leg_crystal_dragonfly_bit.png`
Приложи `leg_crystal_dragonfly_master.png`.
```
Match the attached reference exactly: same hand-painted cozy mobile-game style, same palette, same outline weight, same soft cel shading and glossy highlight as this bug character. Draw only a single small game particle that belongs to this character: one small faceted ice-blue crystal shard, clear and glassy, with a soft rainbow refraction glint on one facet and a tiny white sparkle at its tip. The object alone, centred, filling about 70% of the square, light from the top-left. No bug, no character, no face. No frames, no circles, no borders, no ring, no medallion, no badge behind it, no shadow on the background, no text. Solid flat pure magenta #FF00FF background everywhere around it, and no magenta or hot pink inside the object. Square 512x512.
```

### 430. Частица: Гусеница-феникс → `fx_leg_phoenix_caterpillar_bit.png`
Приложи `leg_phoenix_caterpillar_master.png`.
```
Match the attached reference exactly: same hand-painted cozy mobile-game style, same palette, same outline weight, same soft cel shading and glossy highlight as this bug character. Draw only a single small game particle that belongs to this character: one small phoenix feather made of living flame: a curved feather shape glowing from golden yellow at the quill to deep orange and crimson at the tip, with two tiny ember sparks. The object alone, centred, filling about 70% of the square, light from the top-left. No bug, no character, no face. No frames, no circles, no borders, no ring, no medallion, no badge behind it, no shadow on the background, no text. Solid flat pure magenta #FF00FF background everywhere around it, and no magenta or hot pink inside the object. Square 512x512.
```

### 431. Частица: Скарабей Фаберже → `fx_leg_faberge_scarab_bit.png`
Приложи `leg_faberge_scarab_master.png`.
```
Match the attached reference exactly: same hand-painted cozy mobile-game style, same palette, same outline weight, same soft cel shading and glossy highlight as this bug character. Draw only a single small game particle that belongs to this character: one tiny Fabergé-style jewel: a glossy oval ruby cabochon set in delicate gold filigree with four tiny white pearls around it, sapphire-blue enamel edge. The object alone, centred, filling about 70% of the square, light from the top-left. No bug, no character, no face. No frames, no circles, no borders, no ring, no medallion, no badge behind it, no shadow on the background, no text. Solid flat pure magenta #FF00FF background everywhere around it, and no magenta or hot pink inside the object. Square 512x512.
```

### 432. Частица: Скарабей-археолог → `fx_leg_archaeologist_scarab_bit.png`
Приложи `leg_archaeologist_scarab_master.png`.
```
Match the attached reference exactly: same hand-painted cozy mobile-game style, same palette, same outline weight, same soft cel shading and glossy highlight as this bug character. Draw only a single small game particle that belongs to this character: one small curved terracotta pottery shard with a painted gold and dark-brown stripe pattern (abstract shapes only, no letters, no symbols), a little sandy dust on its edge. The object alone, centred, filling about 70% of the square, light from the top-left. No bug, no character, no face. No frames, no circles, no borders, no ring, no medallion, no badge behind it, no shadow on the background, no text. Solid flat pure magenta #FF00FF background everywhere around it, and no magenta or hot pink inside the object. Square 512x512.
```

### 433. Частица: Пряничная коровка → `fx_leg_gingerbread_ladybug_bit.png`
Приложи `leg_gingerbread_ladybug_master.png`.
```
Match the attached reference exactly: same hand-painted cozy mobile-game style, same palette, same outline weight, same soft cel shading and glossy highlight as this bug character. Draw only a single small game particle that belongs to this character: one small gingerbread cookie crumb shaped like a little star with white icing dots and a red sugar sprinkle, baked texture. The object alone, centred, filling about 70% of the square, light from the top-left. No bug, no character, no face. No frames, no circles, no borders, no ring, no medallion, no badge behind it, no shadow on the background, no text. Solid flat pure magenta #FF00FF background everywhere around it, and no magenta or hot pink inside the object. Square 512x512.
```

### 434. Частица: Золотая коровка → `fx_leg_golden_ladybug_bit.png`
Приложи `leg_golden_ladybug_master.png`.
```
Match the attached reference exactly: same hand-painted cozy mobile-game style, same palette, same outline weight, same soft cel shading and glossy highlight as this bug character. Draw only a single small game particle that belongs to this character: one small flake of shiny gold leaf, slightly curled, catching a bright warm highlight, with a tiny four-point twinkle on its edge. The object alone, centred, filling about 70% of the square, light from the top-left. No bug, no character, no face. No frames, no circles, no borders, no ring, no medallion, no badge behind it, no shadow on the background, no text. Solid flat pure magenta #FF00FF background everywhere around it, and no magenta or hot pink inside the object. Square 512x512.
```

### 435. Частица: Снежный муравей → `fx_leg_snowflake_ant_bit.png`
Приложи `leg_snowflake_ant_master.png`.
```
Match the attached reference exactly: same hand-painted cozy mobile-game style, same palette, same outline weight, same soft cel shading and glossy highlight as this bug character. Draw only a single small game particle that belongs to this character: one small delicate six-pointed snowflake of clear icy crystal, pale blue and white, with a soft frosty sheen. The object alone, centred, filling about 70% of the square, light from the top-left. No bug, no character, no face. No frames, no circles, no borders, no ring, no medallion, no badge behind it, no shadow on the background, no text. Solid flat pure magenta #FF00FF background everywhere around it, and no magenta or hot pink inside the object. Square 512x512.
```

### 436. Частица: Весенняя гусеница → `fx_leg_spring_caterpillar_bit.png`
Приложи `leg_spring_caterpillar_master.png`.
```
Match the attached reference exactly: same hand-painted cozy mobile-game style, same palette, same outline weight, same soft cel shading and glossy highlight as this bug character. Draw only a single small game particle that belongs to this character: one small soft cherry-blossom petal, pale pink with a white base and a fresh dewdrop, gently curled. The object alone, centred, filling about 70% of the square, light from the top-left. No bug, no character, no face. No frames, no circles, no borders, no ring, no medallion, no badge behind it, no shadow on the background, no text. Solid flat pure magenta #FF00FF background everywhere around it, and no magenta or hot pink inside the object. Square 512x512.
```

### 437. Частица: Валентинка-коровка → `fx_leg_valentine_ladybug_bit.png`
Приложи `leg_valentine_ladybug_master.png`.
```
Match the attached reference exactly: same hand-painted cozy mobile-game style, same palette, same outline weight, same soft cel shading and glossy highlight as this bug character. Draw only a single small game particle that belongs to this character: one small glossy candy heart, deep red with a soft pink highlight and a tiny white sparkle, like a sugar sweet. The object alone, centred, filling about 70% of the square, light from the top-left. No bug, no character, no face. No frames, no circles, no borders, no ring, no medallion, no badge behind it, no shadow on the background, no text. Solid flat pure magenta #FF00FF background everywhere around it, and no magenta or hot pink inside the object. Square 512x512.
```

### 438. Частица: Леонардо (мифический) → `fx_myth_leonardo_bit.png`
Приложи `myth_leonardo_master.png`.
```
Match the attached reference exactly: same hand-painted cozy mobile-game style, same palette, same outline weight, same soft cel shading and glossy highlight as this bug character. Draw only a single small game particle that belongs to this character: one small torn scrap of old sepia parchment with faint hand-drawn sketch lines and a tiny sanguine chalk smudge (no letters, no writing), soft curled edge. The object alone, centred, filling about 70% of the square, light from the top-left. No bug, no character, no face. No frames, no circles, no borders, no ring, no medallion, no badge behind it, no shadow on the background, no text. Solid flat pure magenta #FF00FF background everywhere around it, and no magenta or hot pink inside the object. Square 512x512.
```

**Ауры скинов (мягкое свечение за жуком): свечение на ЧЁРНОМ фоне**

Аура рисуется за жуком в витрине, на пьедестале и при открытии скина, накладывается как свет (чёрное становится прозрачным). Центр должен быть пустым и мягким: там стоит жук.

### 439. Аура: Звёздный муравей → `fx_leg_starry_ant_aura.png`
Приложи `leg_starry_ant_master.png`.
```
Match the colours and the painterly style of the attached reference character, but draw ONLY a light effect, not the character: a soft round glow of swirling night-sky light: deep blue and cobalt swirls of luminous brushstrokes spiralling gently around an empty centre, with a few small yellow star twinkles and a warm lemon-yellow inner light. Everything fades smoothly to pure black toward the edges, with no hard edge and no visible shape outline. The middle stays an empty soft glow (a character will stand there). No character, no bug, no objects. No frames, no circles, no borders, no ring outline, no sun rays, no straight light beams, no text. Solid pure BLACK #000000 background. Square 1024x1024.
```

### 440. Аура: Заводной усач → `fx_leg_clockwork_longhorn_aura.png`
Приложи `leg_clockwork_longhorn_master.png`.
```
Match the colours and the painterly style of the attached reference character, but draw ONLY a light effect, not the character: a soft round warm brass-golden glow with tiny floating golden light motes and a few faint amber sparkles drifting around an empty centre, like light inside an old pocket watch. Everything fades smoothly to pure black toward the edges, with no hard edge and no visible shape outline. The middle stays an empty soft glow (a character will stand there). No character, no bug, no objects. No frames, no circles, no borders, no ring outline, no sun rays, no straight light beams, no text. Solid pure BLACK #000000 background. Square 1024x1024.
```

### 441. Аура: Хрустальная стрекоза → `fx_leg_crystal_dragonfly_aura.png`
Приложи `leg_crystal_dragonfly_master.png`.
```
Match the colours and the painterly style of the attached reference character, but draw ONLY a light effect, not the character: a soft round icy glow of pale blue light with delicate prismatic rainbow refraction streaks and tiny white crystal glints around an empty centre. Everything fades smoothly to pure black toward the edges, with no hard edge and no visible shape outline. The middle stays an empty soft glow (a character will stand there). No character, no bug, no objects. No frames, no circles, no borders, no ring outline, no sun rays, no straight light beams, no text. Solid pure BLACK #000000 background. Square 1024x1024.
```

### 442. Аура: Гусеница-феникс → `fx_leg_phoenix_caterpillar_aura.png`
Приложи `leg_phoenix_caterpillar_master.png`.
```
Match the colours and the painterly style of the attached reference character, but draw ONLY a light effect, not the character: a soft round fiery glow: golden-orange light at the centre fading to crimson, with gentle flame wisps and a few ember sparks rising upward around an empty centre. Everything fades smoothly to pure black toward the edges, with no hard edge and no visible shape outline. The middle stays an empty soft glow (a character will stand there). No character, no bug, no objects. No frames, no circles, no borders, no ring outline, no sun rays, no straight light beams, no text. Solid pure BLACK #000000 background. Square 1024x1024.
```

### 443. Аура: Скарабей Фаберже → `fx_leg_faberge_scarab_aura.png`
Приложи `leg_faberge_scarab_master.png`.
```
Match the colours and the painterly style of the attached reference character, but draw ONLY a light effect, not the character: a soft round jewel-toned glow: warm gold light with faint sapphire blue, ruby red and emerald green glints and fine floating gold dust around an empty centre. Everything fades smoothly to pure black toward the edges, with no hard edge and no visible shape outline. The middle stays an empty soft glow (a character will stand there). No character, no bug, no objects. No frames, no circles, no borders, no ring outline, no sun rays, no straight light beams, no text. Solid pure BLACK #000000 background. Square 1024x1024.
```

## Часть 24. Легендарные наряды без арта (444–452)

Каждый промпт в новом чате. Приложи мастер-кадр базового вида (он указан в заголовке). Это только мастер-кадр: позы шага и укуса не нужны, игра покачивает картинку сама.

### 444. Наряд «Витражная пчела»: мастер (приложи bee_master.png)
Сохрани как: `leg_stained_bee_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a stained-glass cathedral bee: the body and wings are made of glowing stained-glass panes in ruby red, cobalt blue, golden yellow and emerald green, separated by thick dark lead lines (#2B2B2B), light shining through the wings.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the character.
```

### 445. Наряд «Фарфоровая гусеница»: мастер (приложи caterpillar_master.png)
Сохрани как: `leg_porcelain_caterpillar_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a porcelain caterpillar: glossy white porcelain body (#F7F7F2) hand-painted with cobalt-blue (#1F3C88) Delft/Gzhel flowers and swirls on every segment, a thin gold rim line between segments.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the character.
```

### 446. Наряд «Муравей-дирижёр»: мастер (приложи ant_master.png)
Сохрани как: `leg_conductor_ant_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a concert conductor ant: glossy black body painted like a tailcoat (#111111) with a crisp white shirt-front pattern on the chest and a tiny gold bow-tie shape painted at the neck, small gold music notes painted on the abdomen.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the character.
```

### 447. Наряд «Жук-астроном»: мастер (приложи scarab_master.png)
Сохрани как: `leg_astronomer_scarab_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: an astronomer beetle: deep night-blue shell (#0D1B2A) painted with a brass (#C9A227) star map: thin constellation lines, tiny stars, a crescent moon and three small planets painted on the shell, brass-tipped antennae.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the character.
```

### 448. Наряд «Ледяной усач»: мастер (приложи longhorn_master.png)
Сохрани как: `leg_ice_longhorn_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: an ice longhorn beetle: translucent pale-ice body (#E8F6FF, #9AD0F5) with white frost patterns and tiny snowflakes painted on the shell, frosted icy tips on the long antennae.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the character.
```

### 449. Наряд «Нефритовый дракон»: мастер (приложи caterpillar_master.png)
Сохрани как: `leg_jade_dragon_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a jade dragon caterpillar: polished jade-green body (#00A86B) with golden (#D4AF37) dragon-scale pattern on each segment, red (#C1121F) and gold cloud-swirl decorations, small golden whisker-like tips on the antennae.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the character.
```

### 450. Наряд «Скарабей фараона»: мастер (приложи scarab_master.png)
Сохрани как: `leg_pharaoh_scarab_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a pharaoh scarab: lapis-lazuli blue shell (#26619C) inlaid with gold (#D4AF37) Egyptian patterns, a golden sun disc painted at the top of the shell, gold stripes like a nemes headdress pattern on the head.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the character.
```

### 451. Наряд «Кувшинковая пчела Моне»: мастер (приложи bee_master.png)
Сохрани как: `leg_monet_bee_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: an impressionist Monet bee: the body is painted with visible soft impressionist brush strokes in water-lily pond colors: soft blue (#7FB3D5), sage green (#A9DFBF) and pale peach-rose (#F5B7B1) water-lily dabs, wings like soft blue watercolor with a tiny lily flower painted on the abdomen.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the character.
```

### 452. Наряд «Тепличная пчёлка»: мастер (приложи bee_master.png)
Сохрани как: `leg_greenhouse_bee_master.png`

```
Edit the attached character. Recolor and repaint ONLY its surface: colors, patterns and small decorations. The outline must stay identical: same pose and view as in the attached image, same silhouette, body proportions, eye shape, size and position, so it can reuse the same animation. Do not make it stand up, do not add arms, hands, clothes, scarves or new body parts. Keep the tool belt with the paintbrush if the original has it. New look: a greenhouse garden bee: fresh leaf-green stripes (#7BC47F) instead of black, warm sunny yellow (#FFE066), tiny pastel cherry-blossom petals painted on the abdomen, wings with soft green leaf veins.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), big glossy eyes with two white highlights, friendly smile, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the character.
```

## Часть 25. Круг 14: рамки боссов, витрина, теплица, события (453–470, Dec 21)

Каждый промпт в новом чате Gemini. Картинку-образец бери из папки refs (имя указано в промпте). Готовые файлы: `BugRestorers/Resources/UIArt/` (кроме картинок для App Store). Источник списка: `reports/meeting_r14.md`, раздел 4.

#### Первая очередь (453–464)

### 453. Рамка поля босса «Сэр Плесень»
→ `boss_frame_mold.png`. Где: вокруг поля на уровнях-боссах вместо красной обводки кодом. Приложи `villain_mold_master.png` (только как образец цвета).

```
Create a game asset: a square picture frame that surrounds a puzzle board on a boss level. Use the attached character ONLY as a colour and mood reference. Do NOT draw the character.
SUBJECT: a thin gilded museum frame, perfectly square, seen straight-on. The frame band is narrow: about 5% of the image width on every side. The inner edge is clean, straight and square. Mould is taking the frame over: glossy green slime drips over the top band, soft green moss cushions and two or three tiny pale-green mushroom caps sit in the four corners, a few short slime drops hang from the top inner edge. The top-center part of the frame (30% of the width) stays flat and free of decoration, a character will sit there later. Corner decorations reach no more than 8% into the opening.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream) plus slime green, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere outside the frame AND inside the opening. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the frame. Square image 1024x1024, the frame fills the image with a small even margin.
```

### 454. Рамка поля босса «Ржавчина»
→ `boss_frame_rust.png`. Приложи `villain_rust_master.png` (образец цвета).

```
Create a game asset: a square picture frame that surrounds a puzzle board on a boss level. Use the attached character ONLY as a colour and mood reference. Do NOT draw the character.
SUBJECT: a thin gilded museum frame, perfectly square, seen straight-on. The frame band is narrow: about 5% of the image width on every side. The inner edge is clean, straight and square. Rust is taking the frame over: orange-brown rust patches flake off the gilding, small riveted iron plates are bolted over the four corners, two loose bolts and one little cogwheel hang on the corners, a few short rust drips run down from the top inner edge. The top-center part of the frame (30% of the width) stays flat and free of decoration, a character will sit there later. Corner decorations reach no more than 8% into the opening.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream) plus rust orange and iron brown, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere outside the frame AND inside the opening. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the frame. Square image 1024x1024, the frame fills the image with a small even margin.
```

### 455. Рамка поля босса «Копоть»
→ `boss_frame_soot.png`. Приложи `villain_soot_master.png` (образец цвета; фиолетовый дымок с него не переносить).

```
Create a game asset: a square picture frame that surrounds a puzzle board on a boss level. Use the attached character ONLY as a colour and mood reference. Do NOT draw the character.
SUBJECT: a thin gilded museum frame, perfectly square, seen straight-on. The frame band is narrow: about 5% of the image width on every side. The inner edge is clean, straight and square. Soot is taking the frame over: charcoal-black soot smudges cover the four corners, small grey smoke curls rise from them, a tiny chimney-sweep brush is stuck in one corner and a burnt-out candle stub sits in another, a little black soot dust falls from the top inner edge. Smoke and soot are black and warm grey only. The top-center part of the frame (30% of the width) stays flat and free of decoration, a character will sit there later. Corner decorations reach no more than 8% into the opening.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream) plus charcoal black and warm grey, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere outside the frame AND inside the opening. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the frame. Square image 1024x1024, the frame fills the image with a small even margin.
```

### 456. Рамка поля босса «Пыльный Король»
→ `boss_frame_king.png`. Приложи `villain_dust_king_master.png` (образец цвета).

```
Create a game asset: a square picture frame that surrounds a puzzle board on a boss level. Use the attached character ONLY as a colour and mood reference. Do NOT draw the character.
SUBJECT: a thin gilded museum frame, perfectly square, seen straight-on. The frame band is narrow: about 5% of the image width on every side. The inner edge is clean, straight and square. Dust is taking the frame over: soft grey dust heaps lie on the top band and in the bottom corners, delicate white cobwebs stretch across the two top corners, a small golden crown ornament with a red gem sits on each top corner, a thin burgundy ribbon is tied around the bottom band. The top-center part of the frame (30% of the width) stays flat and free of decoration, a character will sit there later. Corner decorations reach no more than 8% into the opening.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream) plus dusty warm grey, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere outside the frame AND inside the opening. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the frame. Square image 1024x1024, the frame fills the image with a small even margin.
```

### 457. Рамка «Золотая семья»
→ `sc_golden_family.png`. Где: выдаётся в платном наборе `photoPack` уже сейчас, пока рисуется кодом. Приложи `sc_faberge.png` (образец стиля и подачи).

```
Create a new picture frame in exactly the same art style, line weight and lighting as the attached frame. This is a different frame, not an edit of it.
SUBJECT: a warm polished gold picture frame for a family photo, front view, symmetric, upright rectangle (about 3:4). Soft rounded moulding. At the top center a small carved family crest: three little beetles (big, medium, small) side by side under a tiny crown. Delicate golden leaf garlands run down both sides, a small burgundy ribbon bow at the bottom center. The inner opening is a clean empty upright rectangle with straight edges.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere outside the frame AND inside the opening. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the frame. Image 1024x1024, the frame centered.
```

### 458. Полка теплицы
→ `gh_shelf.png`. Где: под каждым рядом из трёх горшков (один файл используется три раза), чтобы горшки не висели в воздухе. Приложи `gh_pot.png` (масштаб и стиль).

```
Create a game prop in exactly the same art style, line weight and lighting as the attached flower pot. Do NOT draw any pots or plants on it.
SUBJECT: one long greenhouse plant shelf, straight front view. A thick warm wooden plank with a flat empty top surface, wide enough for three flower pots standing side by side. It is held by two white-painted Victorian wrought-iron brackets with simple curls, one near each end. A little green ivy curls around the left bracket and a small patch of moss sits on the right end. Nothing stands on the shelf.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (cream, warm wood brown, soft green), light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the shelf, including between the bracket curls. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the object. Wide image 1536x512, the shelf spans almost the full width.
```

### 459. Пламя серии побед
→ `ui_streak_flames.png`. Где: над кнопкой «Играть» при серии от 3 побед, вместо пламени, нарисованного кодом. Приложи `ui_streak_3.png` (образец цвета пламени).

```
Create a game asset in the same art style as the flame inside the attached lantern. Do NOT draw the lantern.
SUBJECT: one horizontal row of nine friendly cartoon flame tongues standing side by side on a straight invisible baseline, like a cheerful crown of fire above a wide button. The middle flame is the tallest, the heights go down towards both ends, neighbours overlap a little. Each flame has a red-orange base, a bright orange body and a warm yellow core. No faces, no smoke, no sparks, nothing below the baseline.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm palette, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the flames. No gradient, no floor, no shadow, no glow on the background. Do not use magenta, hot pink or purple colors inside the flames. Wide image 1536x512, the row spans almost the full width, the baseline is 6% above the bottom edge.
```

### 460. Карточка события App Store «Зимняя сказка»
→ `store_event_winter_card.jpg` (16:9) и `store_event_winter_page.jpg` (9:16). Где: In-App Event в App Store, событие идёт до 11 января. Приложи `banner_winter_tale.jpg` (место действия и герои). Это цельная сцена, без маджента-фона.

```
Create a wide key-art illustration in exactly the same art style, characters and mood as the attached banner, 16:9 landscape, 1920x1080.
SCENE: the grand entrance hall of a classical art museum on a snowy winter night. Warm golden light from tall arched windows, snow falling outside. A big decorated Christmas tree with gold baubles and tiny picture frames as ornaments stands on the right third. Three chubby cartoon restorer bugs hang a glowing garland on the tree from a little wooden ladder: a red ant with a tiny paintbrush, a green caterpillar in a knitted scarf and a blue longhorn beetle in a red winter hat. Gilded picture frames hang on warm burgundy walls. The central third of the image stays calm and uncluttered for a title added later.
STYLE: cute cozy painted mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E) on every shape, soft cel shading, warm museum palette (burgundy, gold, cream) with soft snowy blue. No text, no letters, no logos, no UI, no watermark.
```

Затем в том же чате: `Now make the same scene as a portrait 9:16 image, 1080x1920, same characters and style, the tree and the bugs in the lower half, calm upper third.`

### 461. Рамка «Витраж»
→ `sc_stained.png`. Где: легендарная рамка витрины (появится в продаже через 9 месяцев после запуска витрины). Приложи `sc_faberge.png` (образец стиля).

```
Create a new picture frame in exactly the same art style, line weight and lighting as the attached frame. This is a different frame, not an edit of it.
SUBJECT: an ornate legendary picture frame, front view, perfectly symmetric: a gothic arched dark-wood frame inlaid with small stained-glass panes in ruby red, sapphire blue, emerald green and amber yellow, thin dark lead lines between the panes, warm light glowing through the glass, small gilded rosettes in the corners. No violet and no pink panes. The inner opening is a clean empty upright rectangle with a rounded top.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere outside the frame AND inside the opening. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the frame. Image 1024x1024, the frame centered.
```

### 462. Рамка «Лоза»
→ `sc_vine.png`. Где: легендарная рамка витрины. Приложи `sc_faberge.png` (образец стиля).

```
Create a new picture frame in exactly the same art style, line weight and lighting as the attached frame. This is a different frame, not an edit of it.
SUBJECT: an ornate legendary picture frame, front view, symmetric overall shape: a carved golden frame wrapped by a living green grapevine with curling tendrils and a few small leaves, two tiny bunches of pale-green and golden-amber grapes, one little red ladybug sitting on a leaf at the top corner. The inner opening is a clean empty upright rectangle with straight edges.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream) plus leaf green, light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere outside the frame AND inside the opening. No gradient, no floor, no shadow on the background. Do not use magenta, hot pink or purple colors inside the frame (the grapes are green and amber, not purple). Image 1024x1024, the frame centered.
```

### 463. Постамент «Музыкальная шкатулка»
→ `sc_musicbox.png`. Где: легендарный постамент витрины (самый ранний из недостающих). Приложи `sc_malachite.png` (образец стиля и ракурса).

```
Create a new display pedestal in exactly the same art style, line weight, lighting and camera angle as the attached pedestal. This is a different object, not an edit of it.
SUBJECT: a small antique wooden music box used as a plinth. The lid is closed and flat on top so a bug figurine can stand on it. Brass corners, a little brass wind-up key on the right side, a carved golden musical note on the front panel, a thin burgundy velvet trim around the lid. The top surface is clearly flat and empty.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream, warm wood), light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the object. No gradient, no floor, no ground shadow. Do not use magenta, hot pink or purple colors inside the object. Image 1024x1024, the object centered.
```

### 464. Постамент «Облако»
→ `sc_cloud.png`. Где: легендарный постамент витрины. Приложи `sc_malachite.png` (образец стиля и ракурса).

```
Create a new display pedestal in exactly the same art style, line weight, lighting and camera angle as the attached pedestal. This is a different object, not an edit of it.
SUBJECT: a soft fluffy cream-white cloud shaped like a round plinth with a flat top where a bug figurine can stand. A thin golden ring with tiny golden stars goes around its middle. The underside has a faint warm peach and gold sunset tint. No pink. The top surface is clearly flat and empty.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (cream, gold, soft peach), light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the object. No gradient, no floor, no ground shadow. Do not use magenta, hot pink or purple colors inside the object. Image 1024x1024, the object centered.
```

#### Вторая очередь (465–470, после решений Игоря)

### 465. Карточка события App Store «Тайны запасника»
→ `store_event_dig_card.jpg` (16:9) и `store_event_dig_page.jpg` (9:16). Событие 18.01–01.02. Приложи `banner_dig.jpg`.

```
Create a wide key-art illustration in exactly the same art style, characters and mood as the attached banner, 16:9 landscape, 1920x1080.
SCENE: the dusty storage vault under a classical art museum. Wooden crates, rolled canvases and shelves fade into warm darkness. On the right third two chubby cartoon restorer bugs dig treasures out of a heap of dust and straw: a red ant with a small brush holds up an old oil lantern, a green scarab beetle lifts a painted Greek amphora out of an open crate, a bronze helmet shines half-buried next to them. Golden dust sparkles in the lantern light. The central third of the image stays calm and uncluttered for a title added later.
STYLE: cute cozy painted mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E) on every shape, soft cel shading, warm museum palette (burgundy, gold, cream, warm wood brown). No text, no letters, no logos, no UI, no watermark.
```

Затем в том же чате: `Now make the same scene as a portrait 9:16 image, 1080x1920, same characters and style, the bugs and the crate in the lower half, calm upper third.`

### 466. Фон ивента «Лунный Новый год»
→ `bg_event_lunar.jpg`. Где: фон мерджа или пропуска 1–8 февраля. Приложи `bg_event_winter.jpg` (образец стиля и глубины). Цельная сцена, без маджента-фона.

```
Create a new portrait background in exactly the same art style, line weight and depth as the attached image, 9:16 portrait, 1080x1920. A different place, not an edit.
SCENE: a museum gallery decorated for Lunar New Year. Red paper lanterns with gold tassels hang from the ceiling, plum blossom branches with white and soft-red flowers stand in blue-and-white porcelain vases, a gilded frame holds a painted scroll of a golden goat, red and gold paper-cut ornaments decorate warm cream walls, a polished wooden floor with a red runner carpet. Soft warm evening light. The middle area of the image stays empty and calm for game UI. No characters.
STYLE: cute cozy painted mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E), soft cel shading, warm museum palette of crimson, gold and cream with small jade-green accents. No text, no letters, no logos, no watermark.
```

### 467. Баннер «Лунный Новый год»
→ `banner_lunar.jpg`. Где: карточка ивента на экране «Ивенты». Приложи `banner_winter_tale.jpg` (образец стиля, героев и формата).

```
Create a new wide event banner in exactly the same art style, characters and format as the attached banner, 3:1, 1536x512. A different scene, not an edit.
SCENE: the museum entrance at dusk, decorated for Lunar New Year: rows of red paper lanterns with gold tassels, plum blossom branches, red and gold paper-cut ornaments on the columns. On the right two chubby cartoon restorer bugs celebrate: a red ant carries a glowing round lantern on a stick, a green caterpillar holds a little golden goat figurine. The left half is calmer, for a title added later. Full-bleed painted scene.
STYLE: cute cozy painted mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E), soft cel shading, warm museum palette of crimson, gold and cream. No text, no letters, no logos, no watermark.
```

### 468. Трофеи «Тайны зала»
(6 картинок, шаблон) → `trophy_<зал>.png`. Где: появляется в зале после разгадки его тайны. Приложи `sc_malachite.png` (образец стиля). Каждый предмет — в новом чате, подставляя строку SUBJECT.

```
Create a small museum trophy object in exactly the same art style, line weight and lighting as the attached pedestal. This is a different object, not an edit of it.
SUBJECT: <one line from the list below>. The object rests on a small burgundy velvet cushion with gold tassels. Three-quarter front view, one single object, centered.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream), light from top-left. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the object. No gradient, no floor, no ground shadow. Do not use magenta, hot pink or purple colors inside the object. Image 1024x1024.
```

| Файл | Строка SUBJECT |
|---|---|
| `trophy_lobby.png` | `the big ornate brass master key of the museum with a red ribbon` |
| `trophy_renaissance.png` | `an old wooden painter's brush with a worn golden ferrule and a tip dipped in blue paint` |
| `trophy_post_impressionism.png` | `a wooden painter's palette covered with thick dabs of yellow, blue and orange paint, with a palette knife` |
| `trophy_dutch_golden_age.png` | `a single large glowing pearl earring on a tiny brass stand` |
| `trophy_ukiyo_e.png` | `a carved cherry-wood printing block showing a great wave, with a small round baren pad next to it` |
| `trophy_modern.png` | `a little red-and-gold artist's signature seal stamp with its open ink pad` |

### 469. Баннер «Ночной вернисаж»
→ `banner_vernissage.jpg`. Где: карточка нового ивента-серии. Приложи `banner_winter_tale.jpg` (образец стиля, героев и формата).

```
Create a new wide event banner in exactly the same art style, characters and format as the attached banner, 3:1, 1536x512. A different scene, not an edit.
SCENE: a museum gallery at night during a festive opening evening. Warm spotlights fall on a row of gilded picture frames, paper lanterns and a deep-blue night sky with a crescent moon show through a tall arched window, a red velvet rope runs along the floor. On the right three chubby cartoon restorer bugs stand proudly on a small winners' podium holding tiny brushes: a red ant in the middle, a blue longhorn beetle and a green caterpillar at the sides. The left half is calmer, for a title added later. Full-bleed painted scene.
STYLE: cute cozy painted mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E), soft cel shading, warm museum palette of burgundy, gold and cream with deep navy blue. No text, no letters, no logos, no watermark.
```

### 470. Медальон «Ночной вернисаж»
→ `ev_vernissage.png`. Где: значок ивента в списке и календаре. Приложи `ev_race.png` (образец формы, ободка и стиля).

```
Edit the attached medallion. Keep the round brass porthole rim with rivets exactly as it is: same shape, size, thickness and lighting. Replace ONLY the picture inside the glass: a deep navy-blue night sky with a golden crescent moon and three small golden stars above a single lit gilded picture frame with a tiny red velvet curtain. Remove the flags and the stopwatch.
STYLE: cute cozy mobile-game art, chunky cartoon shapes, thick dark-brown outline (#3A1F0E, about 6px at 1024px), soft cel shading with one highlight, warm museum palette (burgundy, gold, cream) plus navy blue. No text, no letters, no watermark.
BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the medallion. No gradient, no shadow on the background. Do not use magenta, hot pink or purple colors inside the medallion. Image 1024x1024, the medallion centered.
```

Итого: 18 промптов (453–470), 25 картинок. Первая очередь — 12 промптов и 13 картинок.
