// DS5500 Presentation 3: ACP vs. retrofit for Boston offices under BERDO.
// Follows the team's PowerPoint draft (Team7_BERDO_Integrated_Data_and_Optimizer.pptx),
// rebuilt here so figures and numbers come straight from the pipeline outputs.
//
// Build (from the repo root; --root lets the deck read dbt/ outputs and seeds):
//   PDF : typst compile --root . presentation-3/slides.typ presentation-3/slides.pdf
//         (add `--input backup=true` to include the backup slide after the references)
//   PPTX: uvx --from touying touying compile --root . --format pptx \
//           presentation-3/slides.typ --output presentation-3/slides.pptx
// Refresh the numbers first with `uv run python presentation-3/make_data.py`.
//
// The PPTX holds one rendered image per slide plus the speaker notes, so edit here,
// not in PowerPoint. Notes are tagged with who presents: [KT], [ZW], [KL].

#import "@preview/touying:0.7.4": *
#import themes.simple: *
#import "@preview/lilaq:0.6.0" as lq
#import "@preview/fletcher:0.5.8" as fletcher: diagram, edge, node

#let case-photo = "img/farnsworth.jpg"  // bostonofficespaces.com listing
#let case-map = "img/map.png"  // make_map.py

// ---- data ------------------------------------------------------------------

#let stats = json("data/stats.json")
#let outcomes = csv("data/outcomes.csv", row-type: dictionary)
// 20-year outcomes under the illustrative grid and price scenarios (dbt/seeds/energy_scenarios.csv)
#let scen = csv("../dbt/analysis_outputs/energy_scenario_outcomes.csv", row-type: dictionary)
#let case = csv("data/case_study.csv", row-type: dictionary)
#let breakeven = csv("../dbt/analysis_outputs/breakeven_acp.csv", row-type: dictionary,
  ).map(r => float(r.breakeven_acp_usd_per_t))
#let standards = csv("../dbt/seeds/berdo_emissions_standards.csv", row-type: dictionary).filter(r => (
  r.building_use == "Office"
))
// k-sensitivity of the cheapest compliant pick, with 5-year energy bills (dbt/financial_k_sensitivity.py).
// report/data/financial_k_summary.csv is an older run without energy costs; don't use it here.
#let ksens = csv("../dbt/analysis_outputs/financial_k_summary.csv", row-type: dictionary)
// leave-one-out validation of the matching on ComStock offices (dbt models analysis_loo_*)
#let loo = csv("../dbt/analysis_outputs/loo_k_summary.csv", row-type: dictionary)
#let lootest = csv("../dbt/analysis_outputs/loo_tests.csv", row-type: dictionary)
// Farnsworth's options over 2030-2034 (undiscounted 5-year screen)
#let farn = csv("data/farnsworth_options.csv", row-type: dictionary)
#let case-row(id) = case.find(r => r.upgrade_id == str(id))
#let farn-row(id) = farn.find(r => r.upgrade_id == str(id))

#let case-results = csv(
  "../dbt/analysis_outputs/case_study_106476.csv",
  row-type: dictionary,
)

#let money(x, digits: 0) = {
  let v = calc.round(float(x), digits: digits)
  let s = str(calc.abs(v))
  let (whole, frac) = if s.contains(".") { s.split(".") } else { (s, none) }
  let out = ""
  for (i, ch) in whole.clusters().rev().enumerate() {
    if i > 0 and calc.rem(i, 3) == 0 { out = "," + out }
    out = ch + out
  }
  (if v < 0 { "−" } else { "" }) + "$" + out + (if frac != none { "." + frac } else { "" })
}
#let thousands(x) = money(float(x) / 1000) + "k"

#let chart(body) = {
  set text(size: 12pt)
  body
}

// ---- look ------------------------------------------------------------------

#let ink = rgb("#0b0b0b")
#let ink-2 = rgb("#52514e")
#let muted = rgb("#8a8984")
#let rule = rgb("#d9d8d3")
#let navy = rgb("#1d3557")
// categorical slots from the dataviz reference palette (light), fixed order
#let c-blue = rgb("#2a78d6")
#let c-orange = rgb("#eb6834")
#let c-aqua = rgb("#1baf7a")
#let c-gray = rgb("#a8a7a1")
#let green-box = rgb("#e7f4ec")
#let green-edge = rgb("#2e7d4f")

// The five sections of the talk; a strip at the top shows where we are.
#let stops = ([The building], [Data science], [The decision], [Results], [Implications])

#let progress(at) = {
  set text(size: 9.5pt)
  grid(
    columns: stops.len(),
    column-gutter: 4pt,
    ..stops
      .enumerate()
      .map(((i, s)) => {
        let on = i + 1 == at
        let done = at != none and i + 1 < at
        block(width: 100%, {
          rect(width: 100%, height: 4pt, radius: 2pt, stroke: none, fill: if on { navy } else if done {
            navy.lighten(60%)
          } else { rule })
          v(-6pt)
          text(fill: if on { navy } else { muted }, weight: if on { "bold" } else { "regular" })[#(i + 1). #s]
        })
      }),
  )
}

// Green box at the bottom of a slide: the one sentence to remember.
#let takeaway(body) = block(
  width: 100%,
  inset: (x: 14pt, y: 9pt),
  radius: 6pt,
  fill: green-box,
  stroke: (left: 4pt + green-edge),
  text(size: 16pt, fill: ink)[#body],
)

// A content slide: progress strip, a title that states the point, then the body.
#let s(title, stop: none, config: (:), body) = slide(config: config, {
  if stop != none { progress(stop) } else { v(17pt) }
  v(4pt)
  text(size: 25pt, weight: "bold", fill: navy, title)
  v(6pt)
  body
})

#show: simple-theme.with(
  aspect-ratio: "16-9",
  header: none,
  footer: text(fill: muted)[DS5500 · Presentation 3 · Theodoropoulos, Wegrzyniak, Lysytsyna],
  primary: navy,
  subslide-preamble: none,
  config-page(paper: "presentation-16-9", margin: (x: 1.4cm, top: 0.9cm, bottom: 1.1cm)),
)

#set text(font: ("Fira Sans", "Libertinus Sans"), size: 16pt, fill: ink)
#show math.equation: set text(font: ("Fira Math", "New Computer Modern Math"))
#set par(leading: 0.6em)
#set list(spacing: 0.7em, marker: text(fill: navy)[•])
#set table(stroke: none, inset: (x: 8pt, y: 5pt))
#show table.cell.where(y: 0): set text(weight: "bold")
// Number and label every figure and table (feedback from Presentation 1).
#show figure.caption: it => text(size: 12pt, fill: ink-2)[
  #strong[#it.supplement #context it.counter.display(it.numbering).] #it.body
]
#set figure(gap: 8pt)

// ---- 1. title --------------------------------------------------------------

#slide({
  set align(horizon)
  text(size: 13pt, fill: muted, tracking: 1pt)[DS5500 CAPSTONE · PRESENTATION 3 · TEAM 7]
  v(10pt)
  text(size: 38pt, weight: "bold", fill: navy)[Should Boston office owners pay for emissions or invest in retrofits?]
  v(18pt)
  grid(
    columns: (auto, 1fr),
    column-gutter: 16pt,
    row-gutter: 14pt,
    text(size: 14pt, weight: "bold", fill: navy, tracking: 0.5pt)[DOMAIN \ PROBLEM],
    text(size: 19pt)[How can Boston office owners respond to BERDO's emissions limits at the lowest cost?],

    text(size: 14pt, weight: "bold", fill: green-edge, tracking: 0.5pt)[DATA SCIENCE \ PROBLEM],
    text(size: 19pt)[How can we estimate the impact of upgrades on real buildings without directly measuring it?],
  )
  v(28pt)
  text(size: 16pt)[Konstantinos Theodoropoulos · Zachary Wegrzyniak · Kateryna Lysytsyna]
  linebreak()
  text(size: 13pt, fill: muted)[github.com/wegry/DS5500]
})
#speaker-note[
  [KL] Our project is about a decision many Boston building owners face in the next few years: spend money upgrading their buildings, or keep paying the city for excess emissions? And the cheapest choice might not cut emissions enough to meet the standard.

  Before we can compare those choices, we have to estimate what an upgrade would do to a real building's energy and emissions. That estimate is our data science problem, and the cost comparison is our domain problem.
]

// ---- 1b. glossary -----------------------------------------------------------

#let term(name, body) = block(
  width: 100%,
  inset: (left: 10pt, y: 5pt),
  stroke: (left: 3pt + navy.lighten(55%)),
  {
    text(size: 15pt, weight: "bold", fill: navy)[#name]
    linebreak()
    text(size: 13.5pt, fill: ink)[#body]
  },
)

#s([Eight terms we use throughout])[
  #grid(
    columns: (1fr, 1fr),
    column-gutter: 26pt,
    row-gutter: 14pt,
    term(
      [BERDO],
      [Boston's Building Emissions Reduction and Disclosure Ordinance. Large buildings report energy yearly and must stay under emissions limits that step down to zero by 2050.],
    ),
    term(
      [ComStock],
      [A national lab's simulations of U.S. commercial buildings, with energy use before and after each of dozens of retrofits.],
    ),

    term(
      [Emissions intensity & EUI],
      [kg CO#sub[2]e per ft² per year: what BERDO limits. The office limit is 5.3 now and 3.2 from 2030. Energy Use Intensity (EUI) measures energy consumption per ft² per year.],
    ),
    term(
      [Global cost],
      [Total cost over 20 years: equipment, energy bills and emissions cost, with future dollars discounted (EN 15459).],
    ),

    term(
      [ACP],
      [Alternative Compliance Payment: \$#stats.acp_usd_per_t per ton of CO#sub[2]e over the limit, every year. The "pay" option.],
    ),
    term(
      [Grid emissions factor],
      [kg CO#sub[2]e per kWh of electricity. BERDO's falls as the state's renewable requirement (RPS) rises.],
    ),

    term(
      [Retrofit package],
      [An upgrade to the building: LED lighting, insulation, windows, heat pumps. A package bundles several.],
    ),
    term(
      [RPS],
      [Renewable Portfolio Standard: Massachusetts' required share of new renewable power. 27% now, 40% by 2030.],
    ),
  )
]
#speaker-note[
  [KL] Before we start, a few terms we'll use a lot. BERDO is Boston's emissions rule for larger buildings. It limits emissions per square foot. The ACP is a payment for emissions above that limit, and paying it is one way to meet BERDO obligations. A retrofit package combines upgrades, like insulation or heat pumps. ComStock is the national lab's simulation data we borrow retrofit effects from. Global cost means comparing costs over 20 years. And the grid emissions factor tells us how much carbon is counted for electricity use.
]

// ---- 2. the decision in one slide ------------------------------------------

#s([From BERDO records to retrofit candidates], stop: 1)[
  // Disclosure count exported with DuckDB: count(*) from the “Buildings & Campuses”
  // sheet in data/raw/2026-berdo-data-disclosure-9.30.26.xlsx, as in stg_berdo__buildings.
  #let disclosure = csv("data/berdo_disclosure_count.csv", row-type: dictionary).first().records
  #let disclosure-label = disclosure.replace(regex("(\d)(\d{3})$"), captures => captures.captures.join(","))
  #let offices = csv("../dbt/analysis_outputs/berdo_figure_counts.csv", row-type: dictionary).first()
  #let missing-emissions = int(offices.mixed_use_offices) - stats.matched
  #let grid-drop = stats.over_limit_today - stats.over_limit
  #let without-option = stats.over_limit - stats.with_compliant_option
  #let entry(count, label) = block(
    above: 15pt,
    text(size: 15pt)[#text(weight: "bold", fill: navy)[#count] #label],
  )
  #let section(title, color, body) = block(width: 100%, {
    text(size: 15pt, weight: "bold", fill: color)[#title]
    v(7pt)
    line(length: 100%, stroke: 0.6pt + color.lighten(40%))
    v(2pt)
    body
  })
  #let annotation(body) = block(
    above: 15pt,
    text(size: 12pt, fill: ink-2)[#body],
  )
  #v(-2pt)
  #grid(
    columns: (1fr, 1fr, 1fr),
    column-gutter: 26pt,
    align: left + top,
    section([1. Cohort selection], navy, [
      #entry(disclosure-label, [BERDO records])
      #entry(offices.mixed_use_offices, [office or financial-office buildings with a BERDO ID])
      #entry(stats.matched, [offices reporting emissions and matched to ComStock])
      #annotation[#missing-emissions offices excluded because emissions were missing]
    ]),
    section([2. Emissions screening], c-blue, [
      #entry(stats.over_limit_today, [offices above the 2030 limit at today’s grid factor])
      #entry(stats.over_limit, [above the limit with BERDO’s projected grid factor])
      #annotation[#grid-drop offices fall below the limit as the grid decarbonizes]
    ]),
    section([3. Retrofit feasibility], green-edge, [
      #entry(stats.over_limit, [offices above the projected limit screened for retrofits])
      #entry(stats.with_compliant_option, [have at least one modeled retrofit that meets the standard])
      #entry(without-option, [have no modeled retrofit that meets the standard])
    ]),
  )
  #v(16pt)
  #takeaway[Our optimization focuses on the 81 offices projected to exceed the 2030 emissions limit.]
]
#speaker-note[
  #let disclosure = csv("data/berdo_disclosure_count.csv", row-type: dictionary).first().records
  #let disclosure-label = disclosure.replace(regex("(\d)(\d{3})$"), captures => captures.captures.join(","))
  #let grid-drop = stats.over_limit_today - stats.over_limit
  #let without-option = stats.over_limit - stats.with_compliant_option
  [KT] From #disclosure-label BERDO records, we keep office and financial-office properties with IDs and emissions data, then match #stats.matched offices to ComStock. With no retrofit and the same 2030 limit, #stats.over_limit_today offices exceed it using today’s electricity factor, versus #stats.over_limit with BERDO's projected factor. That lower factor alone brings #grid-drop below the limit; energy use is unchanged. Of the #stats.over_limit still over, #stats.with_compliant_option have a modeled retrofit that meets the limit; #without-option do not. An available option is not necessarily the least-cost choice.
]

#s([#stats.over_limit of #stats.matched Boston offices must pay or retrofit by 2030], stop: 1)[
  #set text(size: 15pt)
  #grid(
    columns: (1fr, auto, 1.25fr),
    column-gutter: 18pt,
    align: (left + top, center + horizon, left + top),
    {
      text(size: 21pt, weight: "bold", fill: c-gray.darken(30%))[Pay]
      v(4pt)
      [An *Alternative Compliance Payment (ACP)*: *\$#stats.acp_usd_per_t per ton* of CO#sub[2] over the limit, every year @berdo-acp.]
      v(6pt)
      text(
        fill: ink-2,
      )[Cheap now. Grows as the limit steps down every five years: 3.2 → 2.4 → 1.6 → 0.8 → 0 kg/ft² @berdo-standards.]
    },
    text(size: 24pt, fill: muted)[vs.],
    {
      text(size: 21pt, weight: "bold", fill: c-blue)[Retrofit]
      figure(
        table(
          columns: (auto, 1fr),
          align: (left, left),
          inset: (x: 6pt, y: 4pt),
          table.hline(stroke: 0.8pt),
          table.header([], [Retrofit]),
          table.hline(stroke: 0.5pt),
          [Single], [LED · wall / roof insulation · windows · PV],
          [HVAC], [VRF with DOAS · ground-source heat pump],
          [Pkg 1], [Envelope: walls + roof + windows],
          [Pkg 2, 4], [LED + heat pumps (high / standard efficiency)],
          [Pkg 3], [Pkg 1 + Pkg 2],
          [Pkg 5], [Heat pumps + ventilation upgrades],
          [Pkg 12], [Rooftop PV + roof insulation],
          table.hline(stroke: 0.8pt),
        ),
        caption: [13 of the 23 retrofits in our analysis, from ComStock @comstock.],
      )
    },
  )
  #v(1fr)
  #takeaway[Retrofitting requires an upfront investment but can reduce future energy and compliance costs. *So the answer depends on how far ahead you look.*]
]

#speaker-note[
  [KT] Owners face a choice. They can invest in upgrades, such as better insulation, LED lighting, or heat pumps, to reduce their emissions. Or they can continue operating above the limit and make an Alternative Compliance Payment
  of 234 for every metric ton of excess emissions each year. The important distinction is that retrofits require an upfront investment, while ACPs are recurring and can increase as emissions limits become stricter.

  So the question we're trying to answer is: which option is more cost-effective, and does the cheapest option actually reduce emissions enough to meet the standard?
]

// ---- 3. case study: building and missing outcome -------------------------

#s([24 Farnsworth St: estimating the impact of a retrofit], stop: 1)[
  #let today = float(stats.case_intensity)
  #let as-is = float(case-row(0).intensity)
  #let projected = float(case-row(55).intensity)

  #grid(
    columns: (0.85fr, 1.4fr),
    column-gutter: 22pt,
    align: (left + top, left + top),

    {
      figure(
        image(case-photo, width: 100%, height: 6cm, fit: "cover"),
        caption: [24 Farnsworth St, Boston @bos-listing.],
      )

      v(4pt)
      set text(size: 14pt)
      grid(
        columns: (auto, 1fr),
        column-gutter: 12pt,
        row-gutter: 7pt,
        [*Built*], [1915],
        [*Floor area*], [#str(calc.round(stats.case_gfa_sqft / 1000))k ft²],
        [*Energy*], [65% natural gas],
      )
    },

    {
      set block(spacing: 6pt)
      text(size: 16pt, weight: "bold")[GHG intensity (kg CO#sub[2]e/ft²/yr)]
      v(6pt)

      // Horizontal bars: reported vs. estimated
      for (name, value, color) in (
        ("Reported today", today, navy),
        ("2030, no retrofit: BERDO's grid factor", as-is, c-gray.darken(20%)),
        ("2030, LED + heat pumps: estimated", projected, c-blue),
      ) {
        text(size: 12.5pt, weight: "bold")[#name]
        v(0pt)
        grid(
          columns: (1fr, 45pt),
          column-gutter: 10pt,
          align: (left + horizon, right + horizon),
          block(
            width: 100%,
            height: 14pt,
            fill: rgb("#f0f0ee"),
            rect(
              width: 100% * value / 5.6,
              height: 14pt,
              fill: color,
              stroke: none,
            ),
          ),
          text(size: 15pt, weight: "bold")[#str(calc.round(value, digits: 2))],
        )
        v(2pt)
      }

      line(length: 100%, stroke: 1pt + rule)
      v(2pt)
      text(size: 14pt, fill: c-orange.darken(15%))[
        *2030 BERDO limit: 3.2 kg CO#sub[2]e/ft²/yr*
      ]
      v(2pt)
      text(size: 12pt, fill: ink-2)[
        2030 counts electricity at BERDO's projected factor. The retrofit is a
        Estimated from ComStock (we haven't seen this retrofit happen).
      ]
    },
  )

  #v(8pt)
  #takeaway[
    We know current emissions. Our challenge is to estimate
    *how each retrofit would change them.*
  ]
]
#speaker-note[
  [ZW] Let's look at 24 Farnsworth Street, an office building in
  Boston built in 1915. It's roughly 79,000 square feet, and
  natural gas accounts for about 65 percent of its energy use.

  Its reported emissions intensity is 4.8. By 2030 BERDO counts
  its electricity as cleaner, which alone brings it to about 4.55,
  still above the 2030 limit of 3.2. Our model estimates that LED
  lighting and heat pumps would bring it to about 2.08.

  But there's an important distinction: 4.8 is reported data,
  while 2.08 is an estimate. We haven't observed this retrofit
  happening. Estimating those outcomes is the data science
  problem we're trying to solve.
]


// ---- 3b. prior work ---------------------------------------------------------

#s([Earlier studies had to simulate buildings themselves], stop: 1)[
  #let work(when, title, body) = block(
    width: 100%,
    height: 100%,
    inset: (left: 10pt, rest: 8pt),
    stroke: (left: 3pt + navy),
    {
      text(size: 12pt, fill: muted, tracking: 0.5pt)[#when]
      linebreak()
      text(size: 16pt, weight: "bold", fill: navy)[#title]
      v(4pt)
      text(size: 14pt)[#body]
    },
  )
  #v(6pt)
  #block(height: 7.2cm, grid(
    columns: (1fr, 1fr, 1fr),
    column-gutter: 20pt,
    work(
      [2012–2018],
      [Simulate a few typical buildings],
      [The EU cost-optimal method @eu-cost-optimal and a study of Italian offices @luddeni-office-retrofits model reference buildings themselves, then find each one's cost-optimal retrofits.],
    ),
    work(
      [2016–2023],
      [Model whole cities],
      [Urban energy models, including Boston's @reinhart-ubem-review @cerezo-modeling-boston, assign real buildings to archetypes their authors simulate. Studies of performance standards @bergfeld-dc-beps @andrews-bps-decarbonization look at citywide potential instead of what each owner should do.],
    ),
    work(
      [2021 →],
      [ComStock],
      [A national lab's simulations of U.S. commercial buildings: public since 2021, with retrofits since 2023 @comstock @parker-comstock. So we don't have to run the simulations ourselves.],
    ),
  ))
  #v(1fr)
  #takeaway[We *match each real BERDO office to ComStock* instead of simulating it, then rank its retrofits under an enacted standard.]
]
#speaker-note[
  [ZW] Others have asked similar questions. The EU's cost-optimal method and a study of Italian offices pick retrofits by simulating a handful of typical buildings. Urban energy models, including one of Boston, assign real buildings to archetypes their authors simulate themselves. Studies of performance standards in D.C. and other U.S. cities estimate citywide potential rather than each owner's choice.

  Most of that work predates ComStock, which has been public only since 2021, with retrofits since 2023. It gives us the simulations for free, so our contribution is matching each real Boston office to them and ranking its options under BERDO.
]

// ---- 4. three datasets used ---------------------------------------

// One column per question the estimate answers: its sources, then what they contribute.
#let qcol(accent, question, sources, gives) = block(
  width: 100%,
  height: 5.9cm,
  inset: (left: 10pt, rest: 8pt),
  radius: (right: 4pt),
  stroke: (left: 4pt + accent, rest: 0.6pt + rule),
  align(left)[
    // two lines for every question, so the source lists line up across columns
    #block(height: 2.2em, text(size: 14.5pt, weight: "bold", fill: accent)[#question])
    #set par(leading: 0.45em, spacing: 0.6em)
    #for src in sources [#text(size: 13pt)[#src] \ ]
    #v(1fr)
    #text(size: 12pt, fill: ink-2)[#gives]
  ],
)

#s([Four questions, each answered by different data], stop: 2)[
  #set text(size: 15pt)
  #figure(
    {
      grid(
        // the k-nearest-neighbor match (slides 6-7) links the building to the simulations
        columns: (1fr, 2.1cm, 1fr, 10pt, 1fr, 10pt, 1fr),
        qcol(
          navy,
          [What is the building?],
          ([BERDO disclosures @berdo], [Footprints, parcels @boston-buildings @boston-parcels]),
          [Floor area, energy by fuel, emissions, stories],
        ),
        align(center + horizon, text(size: 12pt, weight: "bold", fill: navy)[k-nearest \ neighbor \ match \ #text(size: 24pt)[⟶]]),
        qcol(
          green-edge,
          [What would a retrofit do?],
          ([ComStock simulations @comstock],),
          [Change in energy by fuel for each of 23 retrofits],
        ),
        [],
        qcol(
          c-orange,
          [What would it cost?],
          ([BTB component costs @btb], [GDP price deflator @bea-deflator]),
          [Installed cost (low / mid / high), lifetimes, 2025 \$],
        ),
        [],
        qcol(
          c-blue,
          [What does the future hold?],
          ([BERDO grid factor @berdo-grid], [Cambium 2024 grid @cambium], [AEO2026 prices @aeo2026], [Carbon cost @epa-scghg]),
          [Limits, energy bills, ACP or carbon cost, 2027–2046],
        ),
      )
      // bracket joining the four columns, with a stem down to the result
      v(-4pt)
      block(width: 100%, height: 7pt, stroke: (left: 0.8pt + navy, right: 0.8pt + navy, bottom: 0.8pt + navy))
      v(-17pt)
      align(center, block(width: 0.8pt, height: 10pt, fill: navy))
      v(-17pt)
      align(center, block(
        inset: 8pt,
        radius: 4pt,
        fill: green-box,
        stroke: 0.8pt + green-edge,
        align(center)[#text(size: 14pt, weight: "bold")[1 row per real building × option] \ #text(
            size: 12.5pt,
            fill: ink-2,
          )[projected emissions · installed cost · energy bill · ACP]],
      ))
    },
    caption: [Sources behind each estimate, by the question they answer (dbt pipeline: github.com/wegry/DS5500).],
  )
  #v(1fr)
  #takeaway[Not a database join: *retrofit effects transfer by matching, costs by component mapping.*]
]
#speaker-note[
  [KT] So how do we estimate the impact of a retrofit that hasn't happened yet? Every estimate answers four questions, each with different data.

  What is the building? BERDO reports its size, energy use and emissions, and the city's footprints and roof heights give us its number of stories.

  What would a retrofit do? ComStock simulates how upgrades change energy use, and we match each real building to similar simulated ones to borrow those effects.

  What would it cost? The Buildings Technology Baseline gives installed costs and lifetimes, which we convert to 2025 dollars.

  What does the future hold? Grid emissions factors from BERDO and Cambium, energy prices from the Annual Energy Outlook, and the EPA's social cost of carbon.

  Together, that's one row per building and retrofit option, and the matching is what links them.
]

// ---- 5. matching ------------------------------------------------------------

#let mnode(pos, title, detail, name, fill: white) = node(
  pos,
  align(center)[#text(size: 13pt, weight: "bold")[#title] \ #text(size: 11.5pt, fill: ink-2)[#detail]],
  name: name,
  width: 4.4cm,
  height: 2cm,
  inset: 5pt,
  corner-radius: 4pt,
  stroke: 0.8pt + navy,
  fill: fill,
)

#s([Similar simulated buildings help us predict retrofit outcomes], stop: 2)[
  #set text(size: 15pt)
  #figure(
    diagram(
      spacing: (10pt, 10pt),
      edge-stroke: 1pt + navy,
      mnode((0, 0), [① Real office], [from BERDO], <b>, fill: green-box),
      mnode((1, 0), [② Filter], [same type and district-energy status], <f>),
      mnode((2, 0), [③ Most similar], [size, EUI, fuel mix, stories], <d>),
      mnode((3, 0), [④ Keep 20], [weight closer matches more], <k>),
      mnode((4, 0), [⑤ Apply], [to the real building's own emissions], <r>, fill: green-box),
      edge(<b>, <f>, "-|>"),
      edge(<f>, <d>, "-|>"),
      edge(<d>, <k>, "-|>"),
      edge(<k>, <r>, "-|>"),
    ),
    caption: [Matching each real building to its 20 most similar simulated buildings (k-nearest neighbors). Read left to right.],
  )
  #v(2pt)
  #grid(
    columns: (auto, 1fr),
    column-gutter: 18pt,
    row-gutter: 12pt,
    align: (left + horizon, left + horizon),
    text(size: 13pt, weight: "bold", fill: green-edge)[MATCH],
    text(size: 16pt)[$
      d(b,c) = underbrace(abs(ln A_b/A_c), "size")
      + underbrace(abs(ln "EUI"_b/"EUI"_c), "energy per ft²")
      + underbrace(1/2 sum_f abs(s_(b,f) - s_(c,f)), "fuel mix")
      + underbrace(abs(ln S_b/S_c), "stories")
    $],

    text(size: 13pt, weight: "bold", fill: green-edge)[PREDICT],
    text(size: 16pt)[$
      hat(G)_b = sum_f G_(b,f) dot r_f,
      quad r_f = (sum_(c in N_b) w_(b c) U_(c,f)) /
      (sum_(c in N_b) w_(b c) B_(c,f))
    $],
  )
  #align(center, text(
    size: 12.5pt,
    fill: ink-2,
  )[$b$ = real building, $c$ = simulated one, $A$ = floor area, $S$ = stories, $N_b$ = its 20 matches. $G_(b,f)$ = reported emissions from fuel $f$; $U$, $B$ = simulated use after / before the upgrade. $w_(b c) = 1 / (d(b,c) + 10^(-6))$ gives closer matches more weight.])
  #v(1fr)
  #takeaway[We keep each building's *real* emissions and borrow only the *% change* from its simulated neighbors.]
]
#speaker-note[
  [KL] Here's how we make those predictions. We match each real BERDO office to simulated ComStock offices that look similar in size, energy use per square foot, fuel mix, and number of stories. We also make sure they have the same district-energy use status.

  We compare size, energy use and stories as log ratios because what matters is relative difference: a 50,000 versus 100,000 square foot building is as far apart as 500,000 versus a million. The absolute value makes half the size and double the size count the same, and it puts all three on one unit-free scale next to the fuel-mix term, which runs from zero to one.

  We keep the twenty closest matches and give more weight to the ones that are most similar. Then we look at how an upgrade changes energy use in those simulations. For example, heat pumps might reduce gas use but increase electricity use.

  We combine the changes for each fuel across the matches and apply them to the real building's reported emissions. So we're not copying a simulated building's final result. We're borrowing the estimated change to predict what might happen to the real building.
]

// ---- 6. sensitivity to k ----------------------------------------------------

#s([Matching similar buildings improves retrofit predictions], stop: 2)[
  #let num = loo.filter(r => r.k not in ("all", "type"))
  #let ks = num.map(r => int(r.k))
  #let mae = num.map(r => float(r.mae_pp))
  #let kmax = ks.last()  // floor(sqrt(number of office models)), set in analysis_loo_predictions
  #let at(k) = float(loo.find(r => r.k == k).mae_pp)
  #let t-all = lootest.find(r => r.comparison == "k=10 minus all")
  #let row(k) = ksens.find(r => r.k == str(k))
  #let stab9 = int(row(9).different_recommendations) / float(row(9).compliant_buildings_compared) * 100
  #grid(
    columns: (1.45fr, 1fr),
    column-gutter: 20pt,
    figure(
      chart(lq.diagram(
        width: 14cm,
        height: 6cm,
        xlim: (0, kmax + 1),
        ylim: (6.4, 8.0),
        xlabel: [Neighbors kept ($k$)],
        ylabel: [Mean error (pct-pts of emissions cut)],
        xaxis: (ticks: (1, 5, 10, 15, 20, kmax), subticks: none),
        yaxis: (subticks: none),
        grid: none,
        lq.hlines(at("all"), stroke: (paint: c-gray.darken(20%), thickness: 1.2pt, dash: "dashed")),
        lq.hlines(at("type"), stroke: (paint: c-orange, thickness: 1.2pt, dash: "dashed")),
        lq.place(kmax + 0.6, at("all"), align: bottom + right, pad(bottom: 2pt, text(
          size: 11pt,
          fill: ink-2,
        )[No matching: all other offices])),
        lq.place(kmax + 0.6, at("type"), align: bottom + right, pad(bottom: 2pt, text(
          size: 11pt,
          fill: c-orange.darken(15%),
        )[Office size class only])),
        lq.plot(ks, mae, stroke: 2pt + navy, mark: "o", mark-size: 4pt, color: navy),
        lq.plot((20,), (at("20"),), stroke: none, mark: "o", mark-size: 9pt, color: c-blue),
        lq.place(20, at("20"), align: top + center, pad(top: 9pt, text(
          size: 11.5pt,
          weight: "bold",
          fill: c-blue,
        )[$k = 20$: #at("20")])),
      )),
      caption: [Leave-one-out validation on 618 simulated Boston offices: hide one, predict its emissions reduction for each of the 23 retrofits, and compare with ComStock's known result.],
    ),
    {
      set text(size: 14.5pt)
      v(10pt)
      list(
        [Matching reduces average prediction error from *7.55* to *6.65* percentage points, an improvement of approximately 12%.],
        [Prediction error levels off around $k = 20$, supporting our choice of 20 neighbors with inverse-distance weighting.],
        [Matching correctly identifies whether a compliant retrofit exists for *88.7%* of buildings over the limit, compared with *76.5%* without matching.],
      )
    },
  )
  #v(6pt)
  #takeaway[Matching helps, though we've only measured that *against other simulations*.]
]
#speaker-note[
  [ZW] To test the matching, we hide each of the 618 simulated Boston offices in turn, treat it as a real building, predict its emissions reduction for all 23 retrofits, and compare with ComStock's known results.

  With 20 neighbors, the average error is 6.65 percentage points, about 12 percent lower than without matching, and more neighbors add little.

  Why 20? Error drops fast up to about 6 neighbors and is pretty flat after that. 20 has the lowest average error and fewer big misses, though anything from about 6 to 24 performs about the same (k = 6 is only 0.2 points worse).

  More importantly, for simulated buildings over the limit, we correctly identify whether a compliant retrofit exists almost 89 percent of the time, versus 77 percent without matching.

  The catch is that these are all simulated buildings. Without real retrofit data, we can't say how accurate this is for actual Boston offices.
]

// ---- 8. the 20-year method, owner vs society --------------------------------

#s([Emissions have different costs for owners and society], stop: 3)[
  #set text(size: 14pt)
  #grid(
    columns: (1fr, auto),
    column-gutter: 18pt,
    align: (left + horizon, center + horizon),
    text(size: 15pt)[For each office we rank *24 alternatives* (23 retrofits + no retrofit) by 20-year cost, and keep both the *cheapest overall* and the *cheapest under the 2030 limit*.],
    block(inset: 6pt, radius: 6pt, stroke: 0.6pt + rule, text(size: 15pt)[
      $
        "Cost" = underbrace(C_"equipment", "install + replace" \ "− value left at yr 20")
        + sum_(t=1)^(20) (overbrace(E_t, "energy bills" \ "in year" t) + overbrace(P_t, "emissions cost" \ "in year" t)) / underbrace((1+r)^t, "future dollars" \ "count less")
      $
    ]),
  )
  #v(2pt)
  #figure(
    table(
      columns: (auto, 1fr, 1fr),
      align: (left, left, left),
      inset: (x: 8pt, y: 3pt),
      table.hline(stroke: 0.8pt),
      table.header([], [Owner's view], [Society's view]),
      table.hline(stroke: 0.5pt),

      [Emissions cost $P_t$],
      [\$234 per ton *above the limit* (ACP).],
      [\$281 per ton on *all emissions* (social cost of carbon) @epa-scghg.],

      [What it represents],
      [Financial payment to the City of Boston.],
      [Estimated economic damage caused by emissions. ACPs are excluded because they are financial transfers.],

      [Discount rate $r$],
      [7% (private cost of capital)],
      [2% (consistent with the carbon damage estimate)],

      table.hline(stroke: 0.8pt),
    ),
    caption: [EN 15459 global cost @en15459, as in the EU cost-optimal method @eu-cost-optimal. Equipment lifetimes from BTB @btb.],
  )
  #v(1fr)
  #takeaway[Emissions impose real economic costs through impacts on health, agriculture and infrastructure.
  ]
]
#speaker-note[
  [ZW] For each building we compare 24 alternatives, the 23 retrofits and doing nothing, and keep both the cheapest overall and the cheapest that meets the 2030 limit. Total cost over 20 years follows the European global cost method: equipment, minus its value left at the end, plus energy bills and emissions costs, with future dollars discounted.

  The key difference is how we value emissions. Owners pay 234 dollars a ton, but only above their limit. Emissions below it still do damage, so for society we use the EPA's social cost of carbon, 281 dollars a ton in 2025 dollars, on all emissions. We leave the ACP out of society's cost, since it's money moving from the owner to the city.

  So the two views can recommend very different retrofits.
]

// ---- 9. answer: BERDO's grid factor and energy prices -------------------------

#s([A cleaner electricity grid matters more than future energy prices], stop: 4)[
  // owner's view, one bar per scenario; the two decomposition scenarios go in the bullets
  #let shown = ("frozen", "projected", "lowogs", "highogs", "higheldmd")
  #let row(sc, p) = scen.find(r => r.scenario == sc and r.perspective == p)
  #let own = shown.map(sc => row(sc, "financial"))
  #let n = own.len()
  #let ys = range(n).rev()  // first scenario on top
  #let asc(arr) = arr.rev()
  #let col(rs, k) = rs.map(r => float(r.at(k)))
  #let u = col(own, "under_limit_anyway")
  #let a = col(own, "no_retrofit")
  #let o = col(own, "retrofit_over")
  #let g = col(own, "retrofit_compliant")
  #let cum(..parts) = range(n).map(i => parts.pos().map(p => p.at(i)).sum())
  #let ua = cum(u, a)
  #let uao = cum(u, a, o)
  #let uaog = cum(u, a, o, g)
  #let soc(sc) = int(row(sc, "societal").retrofit_compliant)
  #let comp = col(own, "retrofit_compliant").slice(1).map(int)
  #let swatch(c, t) = box(baseline: 1pt, rect(width: 11pt, height: 11pt, radius: 2pt, fill: c)) + h(4pt) + t
  #let labels = (
    [Today's levels],
    [AEO baseline],
    [High prices#super[a]],
    [Low prices#super[b]],
    [Data-center demand#super[c]],
  )
  #align(center, text(
    size: 12.5pt,
    swatch(c-aqua, [Under the limit anyway])
      + h(14pt)
      + swatch(c-gray, [Just pay])
      + h(14pt)
      + swatch(c-orange, [Retrofit, still over])
      + h(14pt)
      + swatch(c-blue, [Retrofit, under the limit]),
  ))
  #v(-4pt)
  #grid(
    columns: (1.55fr, 1fr),
    column-gutter: 16pt,
    figure(
      chart(lq.diagram(
        width: 11.2cm,
        height: 4.6cm,
        xlim: (0, stats.over_limit_today),
        ylim: (-0.6, n - 0.4),
        xlabel: [Offices over the limit at today's factor (of #stats.over_limit_today): \ owner's cheapest 20-year option],
        yaxis: (ticks: ys.zip(labels), subticks: none),
        xaxis: (ticks: (0, 25, 50, 75, stats.over_limit_today), subticks: none),
        grid: none,
        lq.hbar(asc(u), asc(ys), fill: c-aqua, stroke: 1.5pt + white, width: 0.62),
        lq.hbar(asc(ua), asc(ys), base: asc(u), fill: c-gray, stroke: 1.5pt + white, width: 0.62),
        lq.hbar(asc(uao), asc(ys), base: asc(ua), fill: c-orange, stroke: 1.5pt + white, width: 0.62),
        lq.hbar(asc(uaog), asc(ys), base: asc(uao), fill: c-blue, stroke: 1.5pt + white, width: 0.62),
        ..range(n)
          .map(i => ((u.at(i), 0), (o.at(i), ua.at(i)), (g.at(i), uao.at(i)))
            .filter(((v, b)) => v >= 3)
            .map(((v, b)) => lq.place(b + v / 2, ys.at(i), text(size: 11.5pt, weight: "bold", fill: white)[#int(v)])))
          .flatten(),
      )),
      caption: [Limit and ACP: BERDO projected grid factor @berdo-grid × (1 − RPS Class I @ma-rps). Bills: AEO2026 New England commercial prices @aeo2026 (#super[a]low and #super[b]high oil & gas supply, #super[c]high electricity demand). Society's grid: Cambium 2024 mid-case @cambium.],
    ),
    {
      set text(size: 14pt)
      v(6pt)
      list(
        [*#int(u.at(1))* of #stats.over_limit_today offices fall under the 2030 limit without a retrofit, as BERDO counts electricity emissions as progressively lower.],
        [Among the remaining offices, *#calc.min(..comp)–#calc.max(..comp)* choose compliant retrofits across the projected energy price scenarios.],
        [Changing energy prices alone leaves the owner's compliant count unchanged at *#int(row("prices_only", "financial").retrofit_compliant)* offices.],
        [From society's perspective, 44–47 offices choose compliant retrofits across the projected price scenarios.],
      )
    },
  )
  #v(1fr)
  #takeaway[BERDO's projected electricity emissions have a greater impact on 2030 compliance than the energy price scenarios we evaluated.]
]
#speaker-note[
  [KL] This slide shows how future electricity emissions and energy prices affect our retrofit recommendations.

  The top bar represents today's conditions, where 99 offices exceed the 2030 emissions limit. Of those, 42 would choose a retrofit that meets the limit.

  However, BERDO projects lower emissions per unit of electricity, partly because Massachusetts requires an increasing share of renewable energy. Under these projections, 18 offices meet the 2030 limit without making any changes to their buildings.

  Among the remaining 81 offices, between 35 and 37 choose compliant retrofits across our different energy price scenarios.

  We also tested changing energy prices alone, which left the number of compliant owner recommendations unchanged.

  This suggests that BERDO's projected electricity emissions have a much greater impact on compliance outcomes than the energy price scenarios we evaluated.
]

// ---- 10. answer: the case, every Farnsworth option's 20-year cost as a swarm -----

// Beeswarm offsets: walk the points in x order and give each the smallest vertical offset
// (0, then alternating up and down in `step`s) at which its circle of diameter `d` clears
// every circle already placed. Takes and returns centimeters.
#let swarm-offsets(xcm, d, step) = {
  let placed = ()
  for xc in xcm {
    let k = 0
    let y = none
    while y == none {
      let m = calc.ceil(k / 2)
      let cand = if calc.odd(k) { m * step } else { -m * step }
      let clear = placed.all(((px, py)) => {
        let dx = calc.abs(px - xc)
        dx >= d or calc.abs(py - cand) >= calc.sqrt(d * d - dx * dx) - 1e-6
      })
      if clear { y = cand }
      k += 1
    }
    placed.push((xc, y))
  }
  placed.map(((_, y)) => y)
}

// Farnsworth's options ranked by 20-year cost, for the swarm's labels and its speaker note
#let case-by-cost(who) = case-results.filter(r => r.perspective == who).sorted(key: r => float(r.global_cost_mid_usd))
#let case-cheapest(who) = case-by-cost(who).first()
#let case-priciest(who) = case-by-cost(who).last()
#let case-priciest-compliant(who) = case-by-cost(who).filter(r => r.meets_standard_at_start == "true").last()
// $ millions, always two decimals ($7.50M, not $7.5M)
#let m2(x) = {
  let c = str(calc.round(x * 100))
  "$" + c.slice(0, c.len() - 2) + "." + c.slice(c.len() - 2) + "M"
}
#let musd(r) = m2(float(r.global_cost_mid_usd) / 1e6)

#s([Back to Farnsworth: only heat pumps beat doing nothing and meet the limit], stop: 4)[
  #let x0 = 1.8
  #let x1 = 8.5
  #let chart-w = 21.5 // cm
  #let chart-h = 5.8 // cm
  #let y-lim = (-0.6, 1.75)
  #let cm-per-x = chart-w / (x1 - x0)
  #let cm-per-y = chart-h / (y-lim.at(1) - y-lim.at(0))
  #let dot = 0.36 // cm, a little more than the 10pt markers so they don't touch
  #let rows = (("financial", 1, [Owner]), ("societal", 0, [Society]))
  // one entry per option on the chart: (x in $M, y, meets the limit, no retrofit, upgrade id)
  #let pts = {
    rows
    .map(((who, row, _)) => {
      let opts = case-results
        .filter(r => r.perspective == who)
        .map(r => (float(r.global_cost_mid_usd) / 1e6, r.meets_standard_at_start == "true", r.upgrade_id == "0", r.upgrade_id))
        .filter(((x, ..)) => x <= x1)
        .sorted(key: ((x, ..)) => x)
      let dy = swarm-offsets(opts.map(((x, ..)) => (x - x0) * cm-per-x), dot, dot / 3)
      opts.zip(dy).map((((x, ok, base, id), d)) => (x, row + d / cm-per-y, ok, base, who + "/" + id))
    })
    .flatten()
    .chunks(5)
  }
  #let pick(f) = {
    let sel = pts.filter(f)
    (sel.map(p => p.at(0)), sel.map(p => p.at(1)))
  }
  // where an option's dot sits in a row (x past the axis for off-scale options)
  #let dot-at(who, r) = {
    let p = pts.find(p => p.at(4) == who + "/" + r.upgrade_id)
    if p == none { (x1, rows.find(((w, ..)) => w == who).at(1)) } else { (p.at(0), p.at(1)) }
  }
  // one label, with a leader line to its dot in each row; lines go under the dots and label
  #let leaders(at, ends) = ends.map(((ex, ey)) => lq.plot((at.at(0), ex), (at.at(1), ey), mark: none, stroke: 0.7pt + ink-2))
  #let label(at, fill, body, weight: "regular") = lq.place(..at, align: center + horizon, box(
    fill: white,
    inset: (x: 3pt, y: 2pt),
    align(center, text(size: 11.5pt, fill: fill, weight: weight, body)),
  ))
  #let both(f) = rows.map(((who, ..)) => dot-at(who, f(who)))
  #let hp = both(case-cheapest)
  #let vrf = both(case-priciest-compliant)
  #let geo = both(case-priciest)
  #let hp-at = (hp.at(0).at(0) - 0.5, 0.5)
  #let vrf-at = ((vrf.at(0).at(0) + vrf.at(1).at(0)) / 2 - 0.3, 0.5)
  #let geo-at = (x1 - 0.65, 0.5)
  #let legend-dot(fill, stroke, label) = box(baseline: 1pt, circle(radius: 4.5pt, fill: fill, stroke: stroke)) + h(4pt) + label

  #align(center, text(size: 13pt)[
    #legend-dot(c-blue, none, [Meets the 2030 limit]) #h(18pt)
    #legend-dot(c-gray, none, [Over the limit]) #h(18pt)
    #legend-dot(white, 1.5pt + ink, [No retrofit])
  ])
  #v(-4pt)
  #figure(
    chart(lq.diagram(
      width: chart-w * 1cm,
      height: chart-h * 1cm,
      xlim: (x0, x1),
      ylim: y-lim,
      xlabel: [20-year cost, 2027–2046 (2025 dollars, discounted)],
      xaxis: (ticks: range(2, 9).map(t => (t, [\$#(t)M])), subticks: none),
      yaxis: (ticks: rows.map(((_, row, label)) => (row, text(size: 14pt, weight: "bold")[#label])), subticks: none),
      grid: none,
      lq.hlines(..rows.map(((_, row, _)) => row), stroke: 0.6pt + rule),
      ..leaders(hp-at, hp),
      ..leaders(vrf-at, vrf),
      ..leaders(geo-at, geo),
      lq.plot(..pick(p => not p.at(3) and not p.at(2)), stroke: none, mark: "o", mark-size: 10pt, color: c-gray),
      lq.plot(..pick(p => p.at(2)), stroke: none, mark: "o", mark-size: 10pt, color: c-blue),
      // no retrofit as a ring: a dark dot with a smaller white one on top
      lq.plot(..pick(p => p.at(3)), stroke: none, mark: "o", mark-size: 10pt, color: ink),
      lq.plot(..pick(p => p.at(3)), stroke: none, mark: "o", mark-size: 6.5pt, color: white),
      label(hp-at, c-blue, weight: "bold")[Heat pump boiler \ (cheapest)],
      label(vrf-at, c-blue)[Variable refrigerant flow \ (priciest compliant)],
      label(geo-at, ink-2)[Geothermal \ (priciest, off scale)],
    )),
    caption: [Every option's 20-year cost at 24–32 Farnsworth St; projected grid, mid prices and installation costs.],
  )
  #v(1fr)
  #takeaway[At Farnsworth, the owner's cheapest option is also society's, and it meets the 2030 limit.]
]
#speaker-note[
  [ZW] Back to 24 Farnsworth Street. Each dot is one option's 20-year cost, so further right costs more, with the owner on top and society below. Blue meets the 2030 limit, gray doesn't, and the open circle is doing nothing.

  Many options land near doing nothing, and insulation, solar and lighting don't get Farnsworth under the limit. In both views the cheapest is a heat pump boiler with electric backup: about 515 thousand dollars to install, saving the owner 261 thousand over 20 years and society about 1.26 million, while cutting projected 2030 emissions by 56 percent.

  Compliance isn't automatically cheap, though. The priciest compliant option, variable refrigerant flow heat pumps, costs the owner #musd(case-priciest-compliant("financial")), more than twice the heat pump boiler's #musd(case-cheapest("financial")). Geothermal is off the chart.

  Here, owner and society line up. Across the portfolio, they often don't.
]

// ---- 11. Portfolio-level results -------------------------------------

#s([Retrofits save money, but often fall short of compliance], stop: 4)[

  #set par(spacing: 12pt)

  #let result-bar(label, n, color) = {
    text(size: 13pt, weight: "medium")[#label]
    v(3pt)
    grid(
      columns: (1fr, 28pt),
      column-gutter: 8pt,
      align: horizon,
      box(width: 100%)[
        #rect(
          width: 100%,
          height: 20pt,
          fill: rgb("#eaeaea"),
          radius: 2pt,
          stroke: none,
        )
        #place(top + left)[
          #rect(
            width: n / 81 * 100%,
            height: 20pt,
            fill: color,
            radius: 2pt,
            stroke: none,
          )
        ]
      ],
      text(size: 16pt, weight: "bold", fill: navy)[#n],
    )
    v(10pt)
  }

  #grid(
    columns: (0.85fr, 1.15fr),
    column-gutter: 30pt,
    {
      text(size: 17pt, weight: "bold", fill: navy)[
        Total 20-year savings
      ]
      v(12pt)

      text(size: 38pt, weight: "bold", fill: green-edge)[\$39M]
      linebreak()
      text(size: 15pt)[From the owner's perspective]

      v(16pt)

      text(size: 38pt, weight: "bold", fill: green-edge)[\$103M]
      linebreak()
      text(size: 15pt)[From society's perspective]

      v(12pt)
      text(size: 11pt, fill: muted)[
        Compared with no retrofit, across 81 offices.
      ]
    },
    {
      text(size: 17pt, weight: "bold", fill: navy)[
        Offices meeting the 2030 limit
      ]
      v(10pt)

      result-bar([Have a compliant option], 71, muted)
      result-bar([Society's cheapest option], 46, green-edge)
      result-bar([Owner's cheapest option], 35, c-blue)

      text(size: 11pt, fill: muted)[
        Out of 81 offices exceeding the projected 2030 emissions limit.
      ]
    },
  )

  #v(1fr)
  #takeaway[
    A compliant retrofit is available for 71 offices in our model, but it is the cheapest choice for only 35 owners.
  ]
]
#speaker-note[
  [??] Looking beyond Farnsworth, we find that investing in a retrofit is cheaper than doing nothing for all 81 offices exceeding the projected 2030 emissions limit, from both perspectives.

  Over 20 years, these investments could generate 39 million dollars in savings for building owners and 103 million dollars in savings for society.

  However, the cheapest option isn't always enough to meet the emissions limit. While 71 offices have a modeled compliant retrofit, only 35 would choose one based on the owner's costs. When we account for climate damages, that number increases to 46.

  This raises an important policy question: are the current compliance payments high enough to incentivize deeper emissions reductions?
]

// ---- 12. answer: break-even ACP -------------------------------------------

#s([Increasing ACPs could lead to deeper emissions reductions], stop: 5)[
  // Empirical CDF of the break-even ACP, counted out of all over-limit offices, so the
  // ones with no compliant retrofit show as the gap between the curve's top and the total.
  #let xmax = 3000
  #let be = breakeven.sorted()
  #let n-opt = be.len()
  #let shown = be.filter(v => v <= xmax)
  #let above = n-opt - shown.len()
  #let today = stats.acp_usd_per_t
  #let at-today = be.filter(v => v <= today).len()
  #let mid = calc.floor(be.len() / 2)
  #let med = if calc.odd(be.len()) {
    be.at(mid)
  } else {
    (be.at(mid - 1) + be.at(mid)) / 2
  }
  // step: end holds each count until the next break-even value
  #let xs = (0,) + shown + (xmax,)
  #let ys = (0,) + range(1, shown.len() + 1) + (shown.len(),)
  #grid(
    columns: (1.45fr, 1fr),
    column-gutter: 20pt,
    figure(
      chart(lq.diagram(
        width: 14cm,
        height: 5.4cm,
        xlim: (0, xmax),
        ylim: (0, stats.over_limit + 9),
        xlabel: [ACP rate (\$ per ton)],
        ylabel: [Offices choosing compliant retrofits],
        xaxis: (
          ticks: (0, 500, 1000, 1500, 2000, 2500, 3000).map(t => (t, [\$#if t >= 1000 [#(t / 1000)k] else [#t]])),
          subticks: none,
        ),
        yaxis: (ticks: (0, 20, 40, 60, stats.over_limit), subticks: none),
        grid: none,
        // all over-limit offices, and the most the curve can reach
        lq.hlines(stats.over_limit, stroke: 0.8pt + rule),
        lq.hlines(n-opt, stroke: (paint: c-gray.darken(20%), thickness: 1pt, dash: "dotted")),
        lq.place(xmax - 40, (n-opt + stats.over_limit) / 2, align: horizon + right, text(
          size: 11pt,
          fill: ink-2,
        )[↕ #(stats.over_limit - n-opt) offices: no retrofit gets under the limit]),
        lq.place(xmax - 40, stats.over_limit, align: bottom + right, pad(bottom: 2pt, text(
          size: 11pt,
          fill: ink-2,
        )[All #stats.over_limit over the limit])),
        lq.vlines(today, stroke: (paint: c-blue, thickness: 1.5pt, dash: "dashed")),
        // median drawn only up to the curve, so it does not cut through the "Today" label
        lq.plot((med, med), (0, be.filter(v => v <= med).len()), mark: none, stroke: (
          paint: c-orange,
          thickness: 1.2pt,
          dash: "dashed",
        )),
        lq.plot(xs, ys, step: end, mark: none, stroke: 2.2pt + navy),
        lq.plot((today,), (at-today,), stroke: none, mark: "o", mark-size: 8pt, color: c-blue),
        lq.place(today, (n-opt + stats.over_limit) / 2, align: horizon + left, pad(left: 5pt, text(
          size: 11.5pt,
          fill: c-blue,
          weight: "bold",
        )[Today: \$#today → #at-today])),
        lq.place(med, 4, align: bottom + left, pad(left: 5pt, text(
          size: 11.5pt,
          fill: c-orange.darken(15%),
          weight: "bold",
        )[Median: \$#calc.round(med)])),
        lq.place(xmax - 40, shown.len(), align: bottom + right, pad(bottom: 4pt, text(
          size: 11pt,
          fill: ink-2,
        )[+#above more above \$3k])),
      )),
      caption: [Over-limit offices whose cheapest 20-year option (owner's view) is a retrofit under the limit, as the ACP rises. Each step is one building's break-even rate.],
    ),
    {
      set text(size: 14.5pt)
      v(10pt)
      list(
        [Even without ACPs, a compliant retrofit is cheapest for *#(be.filter(v => v == 0).len())* offices.],

        [At today's *\$#today/t*, a compliant retrofit is cheapest for *#at-today* of #stats.over_limit offices.],

        [At *\$1,000/t*, that number rises to *#(be.filter(v => v <= 1000).len())*.],

        [For *#(stats.over_limit - n-opt)* offices, none of the evaluated retrofits meets the 2030 limit.],
      )
    },
  )
  #v(12pt)
  #takeaway[Stronger financial incentives could encourage compliance, but some buildings need more effective retrofit options.
  ]
]
#speaker-note[
  [KT] Our results raise an interesting policy question: how much would compliance payments need to increase before meeting the emissions limit becomes the cheapest choice?

  To investigate this, we calculate the break-even payment for each building with a compliant retrofit option.

  Interestingly, even without compliance payments, meeting the limit is the cheapest choice for 29 offices. At today's rate of 234 dollars per ton, that number increases to 35. At a hypothetical rate of 1,000 dollars per ton, it reaches 50.

  However, for 10 buildings, none of the retrofits we evaluated meets the emissions limit. Increasing the payment alone does not solve their underlying emissions problem.

  So the broader takeaway is that financial incentives matter, but so does having effective retrofit options available.
]

// ---- 13: Monte Carlo -------------------------------------------------------

#s([Within tested ranges, our pick stays near the cheapest], stop: 5)[
  // From dbt/analysis_outputs/monte_carlo_20yr (projected scenario, 5,000 draws, 81 offices):
  // building_summary.csv's probability_original_stays_cheapest and mean_regret_usd, the latter
  // as a share of the pick's mean_global_cost_usd in option_summary.csv.
  #let stability-bar(label, pct, color) = {
    grid(
      columns: (1fr, auto),
      align: horizon,
      text(size: 14pt)[#label],
      text(size: 22pt, weight: "bold", fill: color)[#pct%],
    )
    v(2pt)
    box(width: 100%, {
      rect(width: 100%, height: 14pt, radius: 2pt, fill: rgb("#eaeaea"), stroke: none)
      place(top + left, rect(width: pct / 100 * 100%, height: 14pt, radius: 2pt, fill: color, stroke: none))
    })
  }

  #grid(
    columns: (1.15fr, 1fr),
    column-gutter: 25pt,
    {
      text(size: 16pt, weight: "bold", fill: navy)[What we varied, 5,000 draws per office]
      v(6pt)
      set text(size: 13pt)
      table(
        columns: (auto, 1fr),
        align: (left, left),
        inset: (x: 6pt, y: 4pt),
        stroke: none,
        table.hline(stroke: 0.8pt),
        table.header([*Input*], [*Range drawn from*]),
        table.hline(stroke: 0.5pt),
        [*Installation costs*], [BTB low–high range, per technology],
        [*Energy prices*], [Low–high range (all fuels move together)],
        [*Discount rates*], [Assumed: 5–9% owner, 1–3% society],
        [*Retrofit performance*], [Leave-one-out errors between simulations],
        table.hline(stroke: 0.8pt),
      )
      v(4pt)
      text(size: 13pt, fill: ink-2)[*Held fixed:* the ACP, BERDO's limits, rebates, and how real buildings respond.]
    },
    {
      text(size: 16pt, weight: "bold", fill: navy)[Draws where our pick stays cheapest]
      v(4pt)
      stability-bar([Owner], 75, c-blue)
      v(4pt)
      stability-bar([Society], 80, green-edge)
      v(8pt)
      text(size: 13pt)[When it doesn't, the winner's pretty close. Keeping our pick costs *0.4%* more over 20 years on average (owner), and at most *2%* for any office.]
    },
  )

  #v(1fr)
  #takeaway[This only tests the ranges we chose. It can't catch errors those ranges leave out.]
]
#speaker-note[
  [??] Our costs rest on assumptions, so we reran each office 5,000 times. Installation costs and energy prices come from their published low-to-high ranges, discount rates from ranges we assumed, and retrofit performance from our leave-one-out errors.

  Our pick stays cheapest in 75 percent of draws for owners and 80 percent for society. When it doesn't, it's usually a near-tie. On average, keeping our pick costs owners less than half a percent more over 20 years, and at most about 2 percent for any office.

  This only tests the ranges we chose. All fuel prices move together, so it doesn't capture electricity getting pricier relative to gas. The performance errors come from simulations too. And it holds the ACP and BERDO's limits fixed.
]

// ---- 14. Conclusion --------------------------------------------------------

#s([Data-driven retrofit recommendations can guide policy], stop: 5)[

  #let point(title, body) = {
    text(size: 15pt, weight: "bold", fill: navy)[#title]
    v(3pt)
    text(size: 14pt)[#body]
    v(8pt)
  }

  #grid(
    columns: (1fr, 1fr),
    column-gutter: 25pt,
    {
      text(size: 17pt, weight: "bold", fill: green-edge)[
        What we learned
      ]
      v(10pt)
      point(
        [Decarbonization can pay off],
        [Retrofits offer substantial long-term financial and societal savings.],
      )
      point(
        [Incentives matter],
        [Private financial interests do not always align with societal interests.],
      )
    },
    {
      text(size: 17pt, weight: "bold", fill: navy)[
        Future work
      ]
      v(10pt)
      point(
        [Real-world validation],
        [Validate predictions against observed retrofit outcomes.],
      )
      point(
        [Building compatibility],
        [Improve matching for buildings with unusual fuel mixes and expand available retrofit options.],
      )
      point(
        [Broader applicability],
        [Extend the framework beyond offices and incorporate budget and scheduling constraints.],
      )
    },
  )
  #v(1fr)
  #takeaway[
    Most offices over the limit have a compliant retrofit, but at today's ACP fewer than half of their owners would choose it.
  ]
]
#speaker-note[
  [KT] To wrap up, reducing emissions can generate substantial long-term savings, but owners' financial interests don't always line up with society's. Most offices over the limit have a compliant retrofit, yet at today's ACP fewer than half of their owners would choose it.

  The most valuable extension would be validating against real retrofits, followed by better matching for unusual buildings, more retrofit options, and investment constraints.

  Our data science challenge was estimating retrofit impacts on real buildings using simulated data. Our domain challenge was identifying investments that balance costs and BERDO compliance.
]

// ---- limitations (Report 2, Limitations) ----------------------------------------

#s([Where we could be wrong], stop: 5)[
  #let limit(title, body) = block(
    width: 100%,
    inset: (left: 10pt, rest: 7pt),
    stroke: (left: 3pt + navy),
    {
      text(size: 15pt, weight: "bold", fill: navy)[#title]
      v(2pt)
      text(size: 13pt)[#body]
    },
  )
  #grid(
    columns: (1fr, 1fr),
    column-gutter: 24pt,
    row-gutter: 9pt,
    limit(
      [No real retrofits to check against],
      [We only validated against other simulations. Heat pump predictions are off by 4–15 pct-pts, and a heat pump is the cheapest compliant option for 51 of 71 offices.],
    ),
    limit(
      [Costs are benchmarks],
      [BTB technology prices scaled to matched simulations, with no contractor quotes. We left out Mass Save rebates, so heat pumps probably look pricier than they are.],
    ),
    limit(
      [The match can't see HVAC systems],
      [BERDO has no commercial HVAC labels. Stories are estimated (and missing for 31 offices).],
    ),
    limit(
      [Grid factors are policy choices],
      [BERDO could revise its projected factors. Cambium 2024 came out before the 2025 tax-credit changes.],
    ),
    limit(
      [BERDO is self-reported],
      [119 of 416 offices report no emissions. Going by energy use, about 57% of them are over the limit (vs. 35% of the ones we analyzed), so 81 is probably low.],
    ),
    limit(
      [One decision, made once],
      [We pick one option in 2027 and hold it for 20 years. No staging, budgets or portfolios.],
    ),
  )
  #v(1fr)
  #takeaway[Use these to find buildings worth a closer look. Anyone signing a contract needs a real audit first.]
]
#speaker-note[
  [TBD] Before we wrap up, here's where we could be wrong.

  The biggest one is that we've never checked our predictions against a real retrofit, only against other simulations. Heat pump predictions are off by 4 to 15 points, and heat pumps are most of our compliant recommendations.

  Our costs are benchmarks (BTB prices, no contractor quotes), and we left out Mass Save rebates, so heat pumps probably look more expensive than they really are. The match also can't see a building's HVAC system, and our story counts are estimates. BERDO's grid factors are a policy projection and could change.

  BERDO is self-reported too. 119 of 416 offices don't report emissions, and from their energy use they look more likely to be over the limit, so 81 is probably an undercount.

  Finally, we make one decision in 2027 with no staging or budget. A multi-year plan would be the natural extension.
]

// ---- Bublik & Sweet P -----------------------------------------------------------------

#slide({
  set align(center + horizon)
  text(size: 26pt, weight: "bold", fill: navy)[Team support]
  v(6pt)
  grid(
    columns: (auto, auto),
    column-gutter: 18pt,
    row-gutter: 8pt,
    image("img/bublik.jpg", height: 9cm), image("img/sweet-p.jpg", height: 9cm),
    text(size: 20pt, fill: navy)[*Mr. Bublik*, the 4th teammate],
    text(size: 20pt, fill: navy)[*Sweet P*, the newest addition],
  )
})
#speaker-note[
  [Battle it out]
]

// ---- references ------------------------------------------------------------

#s([References])[
  #set text(size: 7.5pt)
  #set par(justify: false)
  #columns(2, gutter: 20pt, bibliography("refs.yml", title: none, style: "ieee"))
]

// ---- backup (after the references): Farnsworth savings for three options -----------
// Left out unless compiled with `--input backup=true`, and in touying's appendix either way,
// so it never adds to the "n / total" slide count.

#show: appendix

#if sys.inputs.at("backup", default: "false") == "true" [
  #s([Backup: Farnsworth savings for three options], stop: 4, config: config-store(footer-right: [Backup]))[
    #let opts = (
      (15, [Heat pump boiler], green),
      (55, [Package 2], c-blue),
      (21, [Air-handler recovery], c-orange),
    )
    #let lenses = (
      ("financial", [Owner]),
      ("societal", [Society]),
    )
    #let xs = range(lenses.len())
    #let swatch(c, t) = box(
      baseline: 1pt,
      rect(width: 11pt, height: 11pt, radius: 2pt, fill: c),
    ) + h(4pt) + t

    #grid(
      columns: (1.35fr, 1fr),
      column-gutter: 20pt,
      figure(
        {
          align(center, text(
            size: 11pt,
            opts.map(((_, name, color)) => swatch(color, name))
              .join(h(10pt)),
          ))
          v(-2pt)
          chart(lq.diagram(
            width: 13cm,
            height: 5.4cm,
            xlim: (-0.6, 1.6),
            ylim: (0, 1450),
            ylabel: [Savings vs. no retrofit (\$ thousands)],
            xaxis: (
              ticks: xs.zip(lenses.map(l => l.at(1))),
              subticks: none,
            ),
            yaxis: (subticks: none, exponent: 0),
            grid: none,
            ..opts
              .enumerate()
              .map(((j, (id, name, color))) => {
                let vals = lenses.map(l => {
                  let r = case-results.find(r =>
                    r.upgrade_id == str(id)
                    and r.perspective == l.at(0)
                  )
                  float(r.savings_vs_no_upgrade_usd) / 1000
                })
                (
                  lq.bar(
                    xs, vals,
                    offset: (j - 1) * 0.25,
                    width: 0.23,
                    fill: color,
                    stroke: none,
                  ),
                  ..xs.map(i => lq.place(
                    i + (j - 1) * 0.25,
                    vals.at(i),
                    align: bottom,
                    pad(y: 3pt, text(size: 11pt, fill: ink)[
                      #calc.round(vals.at(i))k
                    ]),
                  )),
                )
              })
              .flatten(),
            lq.hlines(0, stroke: 1.2pt + ink),
          ))
        },
        caption: [
          24–32 Farnsworth St: discounted savings over 2027–2046 compared with no retrofit, at baseline
          energy prices and mid installation costs.
        ],
      ),
      {
        set text(size: 14.5pt)
        v(10pt)
        list(
          [*Heat pump boiler with electric backup:* cheapest from both perspectives.],
          [Approximately *\$515k* in installation costs.],
          [*55.7% reduction* in projected 2030 emissions, bringing intensity from 4.55 to 2.02 kg CO#sub[2]e/ft².],
          [Meets the 2030 emissions limit of 3.2.],
        )
      },
    )
    #v(12pt)
    #takeaway[
      At Farnsworth, the same retrofit minimizes owner and societal costs while meeting the 2030 emissions limit.
    ]
  ]
  #speaker-note[
    [ZW] Let's return to our example building at Farnsworth Street.

    With our updated methodology, the cheapest option from both the owner's and society's perspectives is a heat pump boiler with electric backup.

    Although installation costs approximately 515 thousand dollars, the retrofit saves the owner 261 thousand dollars over 20 years compared with doing nothing. When we account for societal costs, those savings increase to approximately 1.26 million dollars.

    The retrofit also reduces projected 2030 emissions by nearly 56 percent, bringing the building comfortably below the 2030 emissions limit.

    In this case, the financial and environmental objectives align. But as we'll see across our entire portfolio of office buildings, that isn't always the case.
  ]
]
