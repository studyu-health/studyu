-- A logged occurrence can use a different unit than its library definition
-- (for example 70 g of a food that the library stores as one 105 g package).
-- Replacing such an occurrence with the definition snapshot must not copy the
-- definition unit onto the logged amount. Keep this logic identical to
-- applyNutritionFoodSnapshot in app/lib/util/nutrition_food_snapshots.dart.
--
-- Same unit: the definition owns serving metadata, the occurrence keeps its
-- amount, and nutrition scales by the amount ratio.
-- Different unit with known totals in the same basis on both sides (grams, or
-- ml for volume entries): the occurrence keeps its quantity fields, and
-- nutrition scales by the ratio of the totals.
-- Otherwise no equivalent quantity is known, so the occurrence stays
-- unchanged.
-- A saved library portion (originalValues._customPortion) never enters a
-- logged occurrence.
--
-- apply_nutrition_food_mutation still reports selectedHistoricalUpdateCount and
-- todayUpdateCount as the number of matching occurrences. An occurrence that
-- stays unchanged because no equivalent quantity is known is still counted.
-- No client shows or evaluates these counts.

-- Total quantity of an entry: grams when the unit weight is known, else ml for
-- a unit with a recorded volume (portionConversion.mlPerUnit), a custom volume
-- portion or a plain ml entry. Mirrors _total in Dart.
CREATE FUNCTION public.nutrition_food_total(p_food jsonb)
RETURNS TABLE (total numeric, basis text)
LANGUAGE sql
IMMUTABLE
SET search_path = public
AS $$
  SELECT
    CASE
      WHEN grams > 0 THEN amount * grams
      WHEN conversion_ml > 0 THEN amount * conversion_ml
      WHEN custom_ml > 0 THEN amount * custom_ml
      WHEN unit = 'ml' THEN amount
    END,
    CASE
      WHEN grams > 0 THEN 'g'
      WHEN conversion_ml > 0 OR custom_ml > 0 OR unit = 'ml' THEN 'ml'
    END
  FROM (
    SELECT
      (p_food->>'amount')::numeric AS amount,
      p_food->>'unit' AS unit,
      CASE
        WHEN jsonb_typeof(p_food->'servingSizeGrams') = 'number'
          THEN (p_food->>'servingSizeGrams')::numeric
      END AS grams,
      CASE
        WHEN (p_food->>'unit') LIKE 'custom:%'
          AND jsonb_typeof(p_food #> '{originalValues,_customPortionMl}') = 'number'
          THEN (p_food #>> '{originalValues,_customPortionMl}')::numeric
      END AS custom_ml,
      CASE
        WHEN jsonb_typeof(p_food #> '{portionConversion,mlPerUnit}') = 'number'
          THEN (p_food #>> '{portionConversion,mlPerUnit}')::numeric
      END AS conversion_ml
  ) AS fields;
$$;

-- Removes saved library portions from an entry and its component snapshots.
CREATE FUNCTION public.nutrition_strip_saved_portions(p_food jsonb)
RETURNS jsonb
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public
AS $$
DECLARE
  v_food jsonb := p_food #- '{originalValues,_customPortion}';
BEGIN
  IF jsonb_typeof(v_food->'componentSnapshots') = 'array' THEN
    v_food := jsonb_set(
      v_food,
      '{componentSnapshots}',
      COALESCE((
        SELECT jsonb_agg(
          public.nutrition_strip_saved_portions(component) ORDER BY ordinality
        )
        FROM jsonb_array_elements(v_food->'componentSnapshots')
          WITH ORDINALITY AS components(component, ordinality)
      ), '[]'::jsonb)
    );
  END IF;
  RETURN v_food;
END;
$$;

CREATE FUNCTION public.nutrition_apply_food_snapshot(
    p_food jsonb,
    p_snapshot jsonb
) RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = public
AS $$
  WITH quantities AS (
    SELECT
      -- A generic measure always converts through its own total, because its
      -- weight depends on the logged conversion and not on the definition.
      (p_food->>'unit') IS NOT DISTINCT FROM (p_snapshot->>'unit')
        AND COALESCE(p_food->>'unit', '') NOT LIKE 'measure:%' AS same_unit,
      CASE
        WHEN (p_food->>'unit') IS NOT DISTINCT FROM (p_snapshot->>'unit')
          AND COALESCE(p_food->>'unit', '') NOT LIKE 'measure:%'
          THEN (p_food->>'amount')::numeric
        WHEN occ.basis = def.basis THEN occ.total
      END AS quantity,
      CASE
        WHEN (p_food->>'unit') IS NOT DISTINCT FROM (p_snapshot->>'unit')
          AND COALESCE(p_food->>'unit', '') NOT LIKE 'measure:%'
          THEN (p_snapshot->>'amount')::numeric
        WHEN occ.basis = def.basis THEN def.total
      END AS basis
    FROM public.nutrition_food_total(p_food) AS occ,
      public.nutrition_food_total(p_snapshot) AS def
  ),
  merged AS (
    SELECT
      q.same_unit,
      q.quantity,
      q.basis,
      CASE
        -- Keep the participant's cached USDA portion rows when the occurrence
        -- uses one of them or the definition has no rows of its own. A JSON
        -- null counts as missing, as in Dart.
        WHEN p_food->>'source' = 'usda'
          AND jsonb_typeof(p_food #> '{originalValues,foodPortions}')
            IS DISTINCT FROM 'null'
          AND p_food #> '{originalValues,foodPortions}' IS NOT NULL
          AND (
            (p_food->>'unit') LIKE 'household:%'
            OR p_snapshot #> '{originalValues,foodPortions}' IS NULL
            OR jsonb_typeof(p_snapshot #> '{originalValues,foodPortions}') = 'null'
          )
          THEN jsonb_set(
            p_snapshot,
            '{originalValues}',
            COALESCE(p_snapshot->'originalValues', '{}'::jsonb)
              || jsonb_build_object(
                'foodPortions', p_food #> '{originalValues,foodPortions}'
              ),
            true
          )
        ELSE p_snapshot
      END AS snapshot
    FROM quantities AS q
  ),
  replaced AS (
    SELECT
      m.same_unit,
      jsonb_set(
        CASE
          WHEN m.same_unit THEN m.snapshot
          ELSE (
            m.snapshot
              - 'unit'
              - 'servingSizeGrams'
              - 'portionReference'
              - 'portionEstimationMethod'
              - 'portionConversion'
          ) || COALESCE((
            SELECT jsonb_object_agg(key, value)
            FROM jsonb_each(p_food)
            WHERE key IN (
              'unit',
              'servingSizeGrams',
              'portionReference',
              'portionEstimationMethod',
              'portionConversion'
            )
          ), '{}'::jsonb)
        END,
        '{nutrition}',
        public.nutrition_scale_json_numbers(
          m.snapshot->'nutrition',
          CASE WHEN m.basis > 0 THEN m.quantity / m.basis ELSE 1 END
        ),
        true
      ) || jsonb_build_object(
        'id', p_food->'id',
        'amount', p_food->'amount',
        'templateId', p_food->'templateId',
        'createdAt', p_food->'createdAt',
        'modifiedAt', p_food->'modifiedAt',
        'parentEntryId', p_food->'parentEntryId'
      ) AS food
    FROM merged AS m
    WHERE m.same_unit OR COALESCE(m.quantity > 0 AND m.basis > 0, false)
  )
  SELECT public.nutrition_strip_saved_portions(COALESCE(
    (
      SELECT CASE
        WHEN r.food ? 'originalValues'
          AND jsonb_typeof(r.food->'originalValues') = 'object'
          THEN jsonb_set(
            r.food,
            '{originalValues}',
            ((r.food->'originalValues') - '_customPortion' - '_customPortionMl')
              || CASE
                WHEN NOT r.same_unit
                  AND p_food #> '{originalValues,_customPortionMl}' IS NOT NULL
                  THEN jsonb_build_object(
                    '_customPortionMl',
                    p_food #> '{originalValues,_customPortionMl}'
                  )
                ELSE '{}'::jsonb
              END
          )
        ELSE r.food
      END
      FROM replaced AS r
    ),
    p_food
  ));
$$;

CREATE OR REPLACE FUNCTION public.nutrition_replace_food_snapshots(
    p_result jsonb,
    p_food_id uuid,
    p_snapshot jsonb,
    p_entry_id text DEFAULT null
) RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = public
AS $$
  SELECT jsonb_set(
    p_result,
    '{result,meals}',
    COALESCE((
      SELECT jsonb_agg(
        jsonb_set(
          meal,
          '{foods}',
          COALESCE((
            SELECT jsonb_agg(
              CASE WHEN food->>'foodId' = p_food_id::text
                AND (p_entry_id IS NULL OR food->>'id' = p_entry_id) THEN
                public.nutrition_apply_food_snapshot(food, p_snapshot)
              ELSE food END
              ORDER BY ordinality
            )
            FROM jsonb_array_elements(COALESCE(meal->'foods', '[]'::jsonb))
              WITH ORDINALITY AS foods(food, ordinality)
          ), '[]'::jsonb),
          true
        )
        ORDER BY meal_ordinality
      )
      FROM jsonb_array_elements(COALESCE(p_result #> '{result,meals}', '[]'::jsonb))
        WITH ORDINALITY AS meals(meal, meal_ordinality)
    ), '[]'::jsonb),
    true
  );
$$;

REVOKE ALL ON FUNCTION public.nutrition_food_total(jsonb)
FROM public, anon, authenticated;
REVOKE ALL ON FUNCTION public.nutrition_strip_saved_portions(jsonb)
FROM public, anon, authenticated;
REVOKE ALL ON FUNCTION public.nutrition_apply_food_snapshot(jsonb, jsonb)
FROM public, anon, authenticated;
REVOKE ALL ON FUNCTION public.nutrition_replace_food_snapshots(
    jsonb, uuid, jsonb, text
)
FROM public, anon, authenticated;
