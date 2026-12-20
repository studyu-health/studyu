BEGIN;

SELECT plan(19);

-- Definition: one 105 g package with 483 kcal.
SELECT is(
    (
        public.nutrition_apply_food_snapshot(
            '{"id":"e1","foodId":"f","amount":70,"unit":"g","servingSizeGrams":1,
              "portionEstimationMethod":"userWeighted","nutrition":{"energyKcal":322}}'::jsonb,
            '{"id":"d","foodId":"f","name":"Bar","amount":1,"unit":"package",
              "servingSizeGrams":105,"portionReference":"1 bag",
              "portionEstimationMethod":"standardUnit","nutrition":{"energyKcal":483}}'::jsonb
        ) - 'nutrition'
    ),
    '{"id":"e1","foodId":"f","name":"Bar","amount":70,"unit":"g","servingSizeGrams":1,
      "portionEstimationMethod":"userWeighted","templateId":null,"createdAt":null,
      "modifiedAt":null,"parentEntryId":null}'::jsonb,
    'a gram occurrence keeps its quantity fields and takes the definition name'
);

SELECT is(
    round((
        public.nutrition_apply_food_snapshot(
            '{"id":"e1","foodId":"f","amount":70,"unit":"g","servingSizeGrams":1,
              "nutrition":{"energyKcal":1}}'::jsonb,
            '{"id":"d","foodId":"f","amount":1,"unit":"package",
              "servingSizeGrams":105,"nutrition":{"energyKcal":483}}'::jsonb
        ) #>> '{nutrition,energyKcal}'
    )::numeric, 6),
    322::numeric,
    'nutrition scales by the ratio of total grams'
);

SELECT is(
    public.nutrition_apply_food_snapshot(
        '{"id":"e2","foodId":"f","amount":200,"unit":"ml","servingSizeGrams":0,
          "nutrition":{"energyKcal":90}}'::jsonb,
        '{"id":"d","foodId":"f","amount":1,"unit":"package",
          "servingSizeGrams":105,"nutrition":{"energyKcal":483}}'::jsonb
    ),
    '{"id":"e2","foodId":"f","amount":200,"unit":"ml","servingSizeGrams":0,
      "nutrition":{"energyKcal":90}}'::jsonb,
    'an occurrence without a known weight stays unchanged'
);

SELECT is(
    (
        public.nutrition_apply_food_snapshot(
            '{"id":"e3","foodId":"f","amount":3,"unit":"serving","servingSizeGrams":35,
              "nutrition":{"energyKcal":1}}'::jsonb,
            '{"id":"d","foodId":"f","amount":1,"unit":"serving",
              "servingSizeGrams":40,"nutrition":{"energyKcal":184}}'::jsonb
        ) #>> '{servingSizeGrams}'
    ),
    '40',
    'with the same unit the definition owns the serving weight'
);

SELECT is(
    (
        public.nutrition_apply_food_snapshot(
            '{"id":"e3","foodId":"f","amount":3,"unit":"serving","servingSizeGrams":35,
              "nutrition":{"energyKcal":1}}'::jsonb,
            '{"id":"d","foodId":"f","amount":1,"unit":"serving",
              "servingSizeGrams":40,"nutrition":{"energyKcal":184}}'::jsonb
        ) #>> '{nutrition,energyKcal}'
    )::numeric,
    552::numeric,
    'with the same unit nutrition scales by the amount ratio'
);

SELECT is(
    (
        public.nutrition_apply_food_snapshot(
            '{"id":"e4","foodId":"f","source":"usda","amount":2,"unit":"household:id:1","servingSizeGrams":15,
              "originalValues":{"foodPortions":[{"id":1,"gramWeight":15}]},
              "nutrition":{"energyKcal":1}}'::jsonb,
            '{"id":"d","foodId":"f","amount":100,"unit":"g","servingSizeGrams":1,
              "originalValues":{"fdcId":171413,"foodPortions":[{"id":2,"gramWeight":20}]},
              "nutrition":{"energyKcal":884}}'::jsonb
        ) -> 'originalValues'
    ),
    '{"fdcId":171413,"foodPortions":[{"id":1,"gramWeight":15}]}'::jsonb,
    'a household occurrence keeps its source portion rows'
);

SELECT is(
    (
        public.nutrition_apply_food_snapshot(
            '{"id":"e5","foodId":"f","source":"usda","amount":50,"unit":"g","servingSizeGrams":1,
              "originalValues":{"foodPortions":[{"id":1,"gramWeight":15}]},
              "nutrition":{"energyKcal":1}}'::jsonb,
            '{"id":"d","foodId":"f","source":"usda","amount":100,"unit":"g","servingSizeGrams":1,
              "originalValues":{"fdcId":171413},"nutrition":{"energyKcal":884}}'::jsonb
        ) -> 'originalValues'
    ),
    '{"fdcId":171413,"foodPortions":[{"id":1,"gramWeight":15}]}'::jsonb,
    'a gram USDA occurrence keeps its rows when the definition has none'
);

SELECT is(
    (
        public.nutrition_apply_food_snapshot(
            '{"id":"e6","foodId":"f","source":"usda","amount":50,"unit":"g","servingSizeGrams":1,
              "originalValues":{"foodPortions":null},"nutrition":{"energyKcal":1}}'::jsonb,
            '{"id":"d","foodId":"f","source":"usda","amount":100,"unit":"g","servingSizeGrams":1,
              "originalValues":{"foodPortions":[{"id":2,"gramWeight":20}]},
              "nutrition":{"energyKcal":884}}'::jsonb
        ) -> 'originalValues'
    ),
    '{"foodPortions":[{"id":2,"gramWeight":20}]}'::jsonb,
    'a JSON null in the occurrence does not erase the definition rows'
);

SELECT is(
    (
        public.nutrition_apply_food_snapshot(
            '{"id":"e7","foodId":"f","source":"usda","amount":50,"unit":"g","servingSizeGrams":1,
              "originalValues":{"foodPortions":[{"id":1,"gramWeight":15}]},
              "nutrition":{"energyKcal":1}}'::jsonb,
            '{"id":"d","foodId":"f","source":"usda","amount":100,"unit":"g","servingSizeGrams":1,
              "originalValues":{"foodPortions":[{"id":2,"gramWeight":20}]},
              "nutrition":{"energyKcal":884}}'::jsonb
        ) -> 'originalValues'
    ),
    '{"foodPortions":[{"id":2,"gramWeight":20}]}'::jsonb,
    'a gram occurrence takes the definition rows when the definition has rows'
);

SELECT is(
    (
        SELECT jsonb_build_object(
            'servingSizeGrams', r->'servingSizeGrams',
            'kcal', round((r #>> '{nutrition,energyKcal}')::numeric, 6)
        )
        FROM public.nutrition_apply_food_snapshot(
            '{"id":"e8","foodId":"f","source":"usda","amount":2,"unit":"household:id:1",
              "servingSizeGrams":15,"nutrition":{"energyKcal":1}}'::jsonb,
            '{"id":"d","foodId":"f","source":"usda","amount":1,"unit":"household:id:1",
              "servingSizeGrams":20,"nutrition":{"energyKcal":100}}'::jsonb
        ) AS r
    ),
    '{"servingSizeGrams":20,"kcal":200}'::jsonb,
    'the same household unit follows the definition weight and the amount ratio'
);

SELECT is(
    (
        SELECT jsonb_build_object(
            'unit', r->'unit',
            'portionReference', r->'portionReference',
            'ml', r #> '{portionConversion,mlPerUnit}',
            'kcal', round((r #>> '{nutrition,energyKcal}')::numeric, 6)
        )
        FROM public.nutrition_apply_food_snapshot(
            '{"id":"e9","foodId":"f","source":"manual","amount":2,"unit":"custom:glass",
              "servingSizeGrams":0,"portionReference":"my glass",
              "portionConversion":{"source":"userDefined","mlPerUnit":125},
              "originalValues":{},"nutrition":{"energyKcal":1}}'::jsonb,
            '{"id":"d","foodId":"f","source":"manual","amount":100,"unit":"ml",
              "servingSizeGrams":0,"originalValues":{},"nutrition":{"energyKcal":45}}'::jsonb
        ) AS r
    ),
    '{"unit":"custom:glass","portionReference":"my glass","ml":125,"kcal":112.5}'::jsonb,
    'a custom volume portion scales by its logged ml against an ml definition'
);

SELECT is(
    public.nutrition_apply_food_snapshot(
        '{"id":"e10","foodId":"f","amount":2,"unit":"custom:glass","servingSizeGrams":0,
          "portionConversion":{"source":"userDefined","mlPerUnit":125},
          "originalValues":{},"nutrition":{"energyKcal":90}}'::jsonb,
        '{"id":"d","foodId":"f","amount":1,"unit":"g","servingSizeGrams":1,
          "originalValues":{},"nutrition":{"energyKcal":2}}'::jsonb
    ),
    '{"id":"e10","foodId":"f","amount":2,"unit":"custom:glass","servingSizeGrams":0,
      "portionConversion":{"source":"userDefined","mlPerUnit":125},
      "originalValues":{},"nutrition":{"energyKcal":90}}'::jsonb,
    'a volume occurrence is never converted to a gram definition'
);

SELECT ok(
    NOT (
        public.nutrition_apply_food_snapshot(
            '{"id":"e11","foodId":"f","amount":100,"unit":"g","servingSizeGrams":1,
              "originalValues":{},"nutrition":{"energyKcal":1}}'::jsonb,
            '{"id":"d","foodId":"f","amount":1,"unit":"g","servingSizeGrams":1,
              "originalValues":{"_customPortion":{"name":"my bowl","size":300}},
              "nutrition":{"energyKcal":2}}'::jsonb
        ) -> 'originalValues' ? '_customPortion'
    ),
    'a saved library portion never enters a logged occurrence'
);

SELECT is(
    (
        SELECT jsonb_build_object(
            'unit', r->'unit',
            'conversion', r->'portionConversion',
            'kcal', round((r #>> '{nutrition,energyKcal}')::numeric, 6)
        )
        FROM public.nutrition_apply_food_snapshot(
            '{"id":"e12","foodId":"f","amount":2,"unit":"measure:tbsp","servingSizeGrams":0,
              "portionConversion":{"source":"volumeDefinition","mlPerUnit":15},
              "originalValues":{},"nutrition":{"energyKcal":1}}'::jsonb,
            '{"id":"d","foodId":"f","amount":100,"unit":"ml","servingSizeGrams":0,
              "portionConversion":{"source":"direct"},
              "originalValues":{},"nutrition":{"energyKcal":884}}'::jsonb
        ) AS r
    ),
    '{"unit":"measure:tbsp","conversion":{"source":"volumeDefinition","mlPerUnit":15},
      "kcal":265.2}'::jsonb,
    'a tablespoon of an ml food scales by its exact volume and keeps its conversion'
);

SELECT is(
    public.nutrition_apply_food_snapshot(
        '{"id":"e13","foodId":"f","amount":1,"unit":"measure:handful","servingSizeGrams":0,
          "portionConversion":{"source":"none"},"originalValues":{},
          "nutrition":{"unavailableNutrients":["energyKcal"]}}'::jsonb,
        '{"id":"d","foodId":"f","amount":100,"unit":"g","servingSizeGrams":1,
          "originalValues":{},"nutrition":{"energyKcal":389}}'::jsonb
    ),
    '{"id":"e13","foodId":"f","amount":1,"unit":"measure:handful","servingSizeGrams":0,
      "portionConversion":{"source":"none"},"originalValues":{},
      "nutrition":{"unavailableNutrients":["energyKcal"]}}'::jsonb,
    'a measure with unknown weight stays unchanged'
);

SELECT is(
    (
        SELECT round((r #>> '{nutrition,energyKcal}')::numeric, 6)
        FROM public.nutrition_apply_food_snapshot(
            '{"id":"e14","foodId":"f","amount":3,"unit":"measure:tbsp","servingSizeGrams":15,
              "portionConversion":{"source":"foodSpecific","gramsPerUnit":15},
              "originalValues":{},"nutrition":{"energyKcal":1}}'::jsonb,
            '{"id":"d","foodId":"f","amount":3,"unit":"measure:tbsp","servingSizeGrams":10,
              "originalValues":{},"nutrition":{"energyKcal":120}}'::jsonb
        ) AS r
    ),
    180::numeric,
    'the same measure unit still converts through the logged weight'
);

SELECT is(
    (
        public.nutrition_apply_food_snapshot(
            '{"id":"e15","foodId":"f","amount":2,"unit":"measure:tbsp","servingSizeGrams":0,
              "portionConversion":{"source":"volumeDefinition","mlPerUnit":15},
              "originalValues":{},"nutrition":{"energyKcal":1}}'::jsonb,
            '{"id":"d","foodId":"f","amount":1,"unit":"serving","servingSizeGrams":0,
              "portionConversion":{"source":"sourceServing","mlPerUnit":200},
              "originalValues":{},"nutrition":{"energyKcal":100}}'::jsonb
        ) #>> '{nutrition,energyKcal}'
    )::numeric,
    15::numeric,
    'two tablespoons scale against a 200 ml serving'
);

SELECT is(
    (
        public.nutrition_apply_food_snapshot(
            '{"id":"e16","foodId":"f","amount":1,"unit":"serving","servingSizeGrams":0,
              "portionConversion":{"source":"sourceServing","mlPerUnit":200},
              "originalValues":{},"nutrition":{"energyKcal":1}}'::jsonb,
            '{"id":"d","foodId":"f","amount":100,"unit":"ml","servingSizeGrams":0,
              "originalValues":{},"nutrition":{"energyKcal":40}}'::jsonb
        ) #>> '{nutrition,energyKcal}'
    )::numeric,
    80::numeric,
    'a 200 ml serving scales against an ml definition'
);

SELECT ok(
    NOT (
        public.nutrition_apply_food_snapshot(
            '{"id":"e17","foodId":"m","amount":1,"unit":"serving","servingSizeGrams":300,
              "originalValues":{},"nutrition":{"energyKcal":1}}'::jsonb,
            '{"id":"d","foodId":"m","amount":1,"unit":"serving","servingSizeGrams":300,
              "originalValues":{},"nutrition":{"energyKcal":500},
              "componentSnapshots":[{"id":"c","foodId":"x","amount":1,"unit":"g",
                "servingSizeGrams":1,"nutrition":{"energyKcal":1},
                "originalValues":{"_customPortion":{"name":"my bowl","size":300}}}]}'::jsonb
        ) #> '{componentSnapshots,0,originalValues}' ? '_customPortion'
    ),
    'component snapshots never carry a saved library portion'
);

SELECT * FROM finish();

ROLLBACK;
