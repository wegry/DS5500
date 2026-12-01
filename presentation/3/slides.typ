// DS5500 Presentation 3: ACP vs. retrofit for Boston offices under BERDO.
// Follows the team's PowerPoint draft (Team7_BERDO_Integrated_Data_and_Optimizer.pptx),
// rebuilt here so figures and numbers come straight from the pipeline outputs.
//
// Build (from the repo root; --root lets the deck read dbt/ outputs and seeds):
//   PDF : typst compile --root . presentation/3/slides.typ presentation/3/slides.pdf
//         (add `--input backup=true` to include the backup slide after the references)
//   PPTX: uvx --from touying touying compile --root . --format pptx \
//           presentation/3/slides.typ --output presentation/3/slides.pptx
// Refresh the numbers first with `uv run python presentation/3/make_data.py`.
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
#let scen = csv("../../dbt/analysis_outputs/energy_scenario_outcomes.csv", row-type: dictionary)
#let case = csv("data/case_study.csv", row-type: dictionary)
#let breakeven = csv("../../dbt/analysis_outputs/breakeven_acp.csv", row-type: dictionary).map(r => float(
  r.breakeven_acp_usd_per_t,
))
#let standards = csv("../../dbt/seeds/berdo_emissions_standards.csv", row-type: dictionary).filter(r => (
  r.building_use == "Office"
))
// k-sensitivity of the cheapest compliant pick, with 5-year energy bills (dbt/financial_k_sensitivity.py).
// report/data/financial_k_summary.csv is an older run without energy costs; don't use it here.
#let ksens = csv("../../dbt/analysis_outputs/financial_k_summary.csv", row-type: dictionary)
// leave-one-out validation of the matching on ComStock offices (dbt models analysis_loo_*)
#let loo = csv("../../dbt/analysis_outputs/loo_k_summary.csv", row-type: dictionary)
#let lootest = csv("../../dbt/analysis_outputs/loo_tests.csv", row-type: dictionary)
// Farnsworth's options over 2030-2034 (undiscounted 5-year screen)
#let farn = csv("data/farnsworth_options.csv", row-type: dictionary)
#let case-row(id) = case.find(r => r.upgrade_id == str(id))
#let farn-row(id) = farn.find(r => r.upgrade_id == str(id))

#let case-results = csv(
  "../../dbt/analysis_outputs/case_study_106476.csv",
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
#let stops = ([The problem], [Data science], [The decision], [Results], [Implications])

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

// a group label above a stack of glossary terms
#let group(name) = text(size: 12pt, weight: "bold", fill: ink-2, tracking: 0.06em, upper(name))

#s([Eight terms we use throughout])[
  #grid(
    columns: (1fr, 1fr),
    column-gutter: 26pt,
    stack(
      spacing: 10pt,
      group[Policy: the rules owners face],
      term(
        [BERDO],
        [Boston's Building Emissions Reduction and Disclosure Ordinance. Large buildings report energy yearly and must stay under emissions limits that step down to zero by 2050.],
      ),
      term(
        [ACP],
        [Alternative Compliance Payment: \$#stats.acp_usd_per_t per ton of CO#sub[2]e over the limit, every year. The "pay" option.],
      ),
      term(
        [RPS],
        [Renewable Portfolio Standard: Massachusetts' required share of new renewable power. 27% now, 40% by 2030.],
      ),
      term(
        [Grid emissions factor],
        [kg CO#sub[2]e per kWh of electricity. BERDO's falls as the state's renewable requirement (RPS) rises.],
      ),
    ),
    stack(
      spacing: 10pt,
      group[Data: what we know about each building],
      term(
        [ComStock],
        [A national lab's simulations of U.S. commercial buildings, with energy use before and after each of dozens of retrofits.],
      ),
      term(
        [Emissions intensity & EUI],
        [kg CO#sub[2]e per ft² per year: what BERDO limits. The office limit is 5.3 now and 3.2 from 2030. Energy Use Intensity (EUI) measures energy consumption per ft² per year.],
      ),
      v(10pt),
      group[Decision: what an owner chooses between],
      term(
        [Retrofit package],
        [An upgrade to the building: LED lighting, insulation, windows, heat pumps. A package bundles several.],
      ),
      term(
        [Global cost],
        [Total cost over 20 years: equipment, energy bills and emissions cost, with future dollars discounted (EN 15459).],
      ),
    ),
  )
]
#speaker-note[
  [KL] Before we start, a few terms we'll use a lot, grouped by policy, data and the decision. On the policy side, BERDO is Boston's emissions rule for larger buildings. It limits emissions per square foot. The ACP is a payment for emissions above that limit, and paying it is one way to meet BERDO obligations. The grid emissions factor tells us how much carbon is counted for electricity use, and it falls as the state's renewable standard rises. For data, ComStock is the national lab's simulation data we borrow retrofit effects from. And for the decision, a retrofit package combines upgrades, like insulation or heat pumps, and global cost means comparing costs over 20 years.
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
        2030 counts electricity at BERDO's projected factor. The retrofit is
        estimated from ComStock (we haven't seen it happen).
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
  #let as-is = float(case-row(0).intensity)
  #let projected = float(case-row(55).intensity)
  [ZW] Let's look at 24 Farnsworth Street, an office building in Boston built in 1915. It's roughly 79,000 square feet, and natural gas accounts for about 65 percent of its energy use.

  Its reported emissions intensity is #stats.case_intensity. By 2030 BERDO counts its electricity as cleaner, which alone brings it to about #calc.round(as-is, digits: 2), still above the 2030 limit of 3.2. Our model estimates that LED lighting and heat pumps would bring it to about #calc.round(projected, digits: 2).

  But #stats.case_intensity is reported data, while #calc.round(projected, digits: 2) is an estimate. We haven't seen this retrofit happen. Estimating those outcomes is the data science problem we're trying to solve.
]


// ---- 2. the decision in one slide ------------------------------------------

#s([#stats.over_limit of #stats.matched Boston offices must pay or retrofit by 2030], stop: 1)[
  #let counts = csv("../../dbt/analysis_outputs/berdo_figure_counts.csv", row-type: dictionary).first()
  #let missing-emissions = int(counts.mixed_use_offices) - stats.matched
  #let grid-drop = stats.over_limit_today - stats.over_limit
  // From the disclosure down to the offices the rest of the talk is about.
  #let step(n, label, fill: white) = block(
    width: 100%,
    height: 2.05cm,
    inset: (x: 6pt, y: 7pt),
    radius: 4pt,
    stroke: 0.6pt + navy.lighten(40%),
    fill: fill,
    align(center + horizon)[#text(size: 19pt, weight: "bold", fill: navy)[#n] \ #text(size: 11pt, fill: ink-2)[#label]],
  )
  #let arrow = align(center + horizon, text(size: 15pt, fill: muted)[→])
  #grid(
    columns: (1fr, 12pt, 1fr, 12pt, 1fr, 12pt, 1fr, 12pt, 1fr),
    step(money(counts.berdo_records).trim("$"), [BERDO records]),
    arrow,
    step(counts.mixed_use_offices, [offices with a BERDO ID]),
    arrow,
    step(stats.matched, [report emissions, matched to ComStock]),
    arrow,
    step(stats.over_limit_today, [over the 2030 limit at today's grid factor]),
    arrow,
    step(stats.over_limit, [still over with BERDO's projected factor], fill: green-box),
  )
  #v(2pt)
  #align(center, text(size: 11.5pt, fill: ink-2)[#missing-emissions offices report no emissions. #grid-drop drop below the limit from BERDO's projected factor alone (same energy use).])
  #v(2pt)
  #set text(size: 14pt)
  #grid(
    columns: (1fr, auto, 1.3fr),
    column-gutter: 16pt,
    align: (left + top, center + horizon, left + top),
    {
      text(size: 19pt, weight: "bold", fill: c-gray.darken(30%))[Pay]
      v(2pt)
      [An *Alternative Compliance Payment (ACP)*: *\$#stats.acp_usd_per_t per ton* of CO#sub[2] over the limit, every year @berdo-acp.]
      v(4pt)
      text(fill: ink-2)[Cheap now. Grows as the limit steps down every five years: 3.2 → 2.4 → 1.6 → 0.8 → 0 kg/ft² @berdo-standards.]
    },
    text(size: 22pt, fill: muted)[vs.],
    {
      text(size: 19pt, weight: "bold", fill: c-blue)[Retrofit]
      figure(
        {
          set text(size: 12.5pt)
          table(
            columns: (auto, 1fr),
            align: (left, left),
            inset: (x: 5pt, y: 2.5pt),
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
          )
        },
        caption: [13 of the 23 retrofits in our analysis, from ComStock @comstock.],
      )
    },
  )
  #v(1fr)
  #takeaway[Retrofits cost more up front, *so the answer depends on how far ahead you look.*]
]
#speaker-note[
  #let counts = csv("../../dbt/analysis_outputs/berdo_figure_counts.csv", row-type: dictionary).first()
  [KT] Farnsworth isn't alone in this problem. BERDO's dataset has #money(counts.berdo_records).trim("$") records. We keep the #stats.matched office buildings that report emissions and match them to ComStock. 
  
  Of those, #stats.over_limit_today exceed the 2030 limit at today's electricity emissions factor. However, by 2030, BERDO counts electricity as cleaner, bringing #(stats.over_limit_today - stats.over_limit) of those buildings under the limit. That leaves us with #stats.over_limit offices.

  The owners have 2 options. They can pay the yearly Alternative Compliance Payment, #stats.acp_usd_per_t dollars for every ton over the limit, as the limit becomes stricter over time, or they can invest in a retrofit, which costs more up front but can reduce future energy bills and compliance payments.

  So which option is cheaper in the long run, and does it actually get the building below the limit?
]

// ---- 3b. prior work ---------------------------------------------------------

#s([Earlier studies had to simulate buildings themselves], stop: 2)[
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
  height: 5.5cm,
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

#s([We combine real building data with simulations to estimate retrofit costs and emissions], stop: 2)[
  #set text(size: 15pt)
  #v(-25pt)
  #set figure(gap: 3pt)
  #figure(
    {
      grid(
        // the k-nearest-neighbor match (slides 6-7) links the building to the simulations
        columns: (1fr, 2.1cm, 1fr, 10pt, 1fr, 10pt, 1fr),
        qcol(
          navy,
          [Building characteristics],
          ([BERDO disclosures @berdo], [Footprints, parcels @boston-buildings @boston-parcels]),
          [Floor area, energy by fuel, emissions, stories],
        ),
        align(center + horizon, text(
          size: 12pt,
          weight: "bold",
          fill: navy,
        )[k-nearest \ neighbor \ match \ #text(size: 24pt)[⟶]]),
        qcol(
          green-edge,
          [Retrofit performance],
          ([ComStock simulations @comstock], [EnergyPlus physics models, 2018 weather]),
          [Change in energy by fuel for each of 23 retrofits],
        ),
        [],
        qcol(
          c-orange,
          [Equipment and installation costs],
          ([BTB component costs @btb], [GDP price deflator @bea-deflator]),
          [Installed cost (low / mid / high), lifetimes, 2025 \$],
        ),
        [],
        qcol(
          c-blue,
          [Future energy and emissions costs],
          (
            [BERDO grid factor @berdo-grid],
            [Cambium 2024 grid @cambium],
            [AEO2026 prices @aeo2026],
            [Carbon cost @epa-scghg],
          ),
          [Limits, energy bills, ACP or carbon cost, 2027–2046],
        ),
      )
      // bracket joining the four columns, with a stem down to the result
      v(-10pt)
      block(width: 100%, height: 7pt, stroke: (left: 0.8pt + navy, right: 0.8pt + navy, bottom: 0.8pt + navy))
      v(-17pt)
      align(center, block(width: 0.8pt, height: 10pt, fill: navy))
      v(-21pt)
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
    caption: [Data sources and their roles in the retrofit analysis.],
  )
  #v(-4pt)
  #takeaway[We estimate retrofit performance through *building matching* \ and installation costs through *component mapping*.]
]
#speaker-note[
  [KT] So how do we actually estimate the impact of a retrofit that hasn't happened yet? To do that, we need to answer four questions.

  First, what do we know about the building? The BERDO dataset reports size, energy use and emissions, and the city's footprints and roof heights give us its number of stories.

  Second, how would a retrofit affect it? This is where ComStock comes in. The National Laboratory of the Rockies samples realistic offices from building-stock data and runs each one through EnergyPlus, a physics-based energy model, once as-is and once per retrofit. By matching real buildings to similar simulated ones, we can estimate how each retrofit would change their energy consumption.

  Now, what would the retrofit cost? The Buildings Technology Baseline gives equipment lifetimes and installation costs, which we convert to 2025 dollars.

  Finally, what does the future hold? Grid emissions factors from BERDO and Cambium, energy prices from the Annual Energy Outlook, and the EPA's social cost of carbon help us look 20 years ahead.

  Together, these data sources give us one row per building and retrofit option, with projected emissions and costs. The matching is what allows us to connect real buildings to simulated retrofit outcomes.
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
      mnode((1, 0), [② Filter], [compatible type, same district energy], <f>),
      mnode((2, 0), [③ Most similar], [size, EUI, stories, fuel mix], <d>),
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
      + underbrace(abs(ln S_b/S_c), "stories; 0 if missing")
      + underbrace(1/2 sum_f abs(s_(b,f) - s_(c,f)), "fuel mix")
    $],

    text(size: 13pt, weight: "bold", fill: green-edge)[PREDICT],
    text(size: 16pt)[$
      hat(G)_b = sum_f G_(b,f) dot r_f,
      quad r_f = (sum_(c in N_b) w_(b c) U_(c,f)) /
      (sum_(c in N_b) w_(b c) B_(c,f))
    $],
  )
  #align(center, text(
    size: 11.5pt,
    fill: ink-2,
  )[$b$ = BERDO building, $c$ = ComStock, $N_b$ = 20 matches; $A$ = floor area, $S$ = stories; $s_(b,f)$ = share of electricity, gas, district heating/cooling combined, or oil/propane; $G_(b,f)$ = reported emissions by fuel; $U/B$ = simulated post/pre use; $w_(b c) = 1 / (d(b,c) + 10^(-6))$.])
  #v(1fr)
  #takeaway[We keep each building's *real* emissions and borrow only the *% change* from its simulated neighbors.]
]
#speaker-note[
  [KL] We match each eligible BERDO office to compatible ComStock models based on floor area, energy use per square foot, fuel mix, and number of stories.

  We use absolute log ratios because relative differences matter more than absolute differences. For example, doubling the floor area produces the same distance regardless of the original building size.

  We keep the twenty closest matches and give more weight to the most similar buildings.

  For each fuel, we calculate the ratio of weighted post-retrofit energy use to weighted baseline energy use. We then apply these ratios to estimate the real building's emissions after the retrofit. This allows us to capture fuel switching, such as decreased natural gas consumption and increased electricity consumption when installing heat pumps.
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
      caption: [Leave-one-out validation on 618 simulated Boston offices: treat one as if it were real, predict its emissions reduction for each of the 23 retrofits from the other 617, and compare with its own simulated result.],
    ),
    {
      set text(size: 14.5pt)
      v(10pt)
      list(
        [Matching reduces average prediction error from *7.55* to *6.65* percentage points, an improvement of approximately 12%.],
        [Prediction error levels off around $k = 20$, supporting our choice of 20 neighbors with inverse-distance weighting.],
        [Matching identifies a compliant retrofit exists for *88.7%* of buildings over the limit, compared with *76.5%* without matching.],
      )
    },
  )
  #v(6pt)
  #takeaway[Matching helps, though we've only measured that *against other simulations*.]
]
#speaker-note[
  [ZW] To test the matching, we take each of the 618 simulated Boston offices in turn and pretend we don't know its retrofit results, as if it were a real BERDO building. We match it to the other 617, predict its emissions reduction for all 23 retrofits, and compare with what ComStock actually simulated for it.

  With 20 neighbors, the average error is 6.65 percentage points, about 12 percent lower than without matching, and more neighbors add little.

  Why 20? Error drops fast up to about 6 neighbors and is pretty flat after that. 20 has the lowest average error and fewer big misses, though anything from about 6 to 24 performs about the same (k = 6 is only 0.2 points worse).

  More importantly, for simulated buildings over the limit, we correctly identify whether a compliant retrofit exists almost 89 percent of the time, versus 77 percent without matching.

  The catch is that these are all simulated buildings. Without real retrofit data, we can't say how accurate this is for actual Boston offices.
]

// ---- 8. the 20-year method, owner vs society --------------------------------

#s([#text(tracking: -0.8pt)[We compare 20-year retrofit costs from owner and societal perspectives]], stop: 3)[
  #set text(size: 14pt)
  #grid(
    columns: (1.2fr, 1fr),
    column-gutter: 18pt,
    align: (left + horizon, center + horizon),
    text(
      size: 15pt,
    )[For each office we rank *24 alternatives* (23 retrofits + no retrofit) by 20-year cost, and keep both the *cheapest overall* and the *cheapest under the 2030 limit*.],
    block(inset: 6pt, radius: 6pt, stroke: 0.6pt + rule, text(size: 15pt)[
      $
        "Cost" = C_"equipment" + sum_(t=1)^(20) (E_t + M_t + P_t) / (1+r)^t
      $
    ]),
  )
  #v(6pt)
  #align(center, text(size: 11.5pt, fill: ink-2)[
    $C_"equipment"$ = present value of installation and replacement costs minus residual value; $E_t$ = annual energy cost; \
    $M_t$ = annual operation and maintenance cost; $P_t$ = annual emissions cost; $r$ = discount rate; $t$ = year of analysis (1–20).
  ])
  #v(6pt)
  #figure(
    text(size: 13.5pt, table(
      columns: (auto, 0.8fr, 1.2fr),
      align: (left, left, left),
      inset: (x: 8pt, y: 5pt),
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
    )),
    caption: [EN 15459 global cost @en15459, as in the EU cost-optimal method @eu-cost-optimal. Equipment lifetimes from BTB @btb.],
  )
  #v(1fr)
  #takeaway[Emissions impose real economic costs through impacts on health, agriculture and infrastructure.
  ]
]
#speaker-note[
  [KT] For each building, we compare 24 alternatives: 23 retrofits and no retrofit. We then keep both the cheapest option overall and the cheapest that meets the 2030 limit, if one exists. Our 20-year cost calculation follows the European global cost method. It includes installation, equipment replacement, energy bills, maintenance, and emissions costs, subtracting the remaining equipment value at the end and discounting future costs.

  The key difference is how we value emissions. Owners pay 234 dollars per ton, but only above BERDO's limit. Emissions below the limit still cause damage, so for society, we use the EPA's social cost of carbon, equivalent to 281 dollars per ton in 2025 dollars, on all emissions. We exclude ACPs from society's cost because they are financial transfers from the owner to the city.

  We also use different discount rates: 7% for owners and 2% for society. These differences can lead to very different retrofit recommendations.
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
  [KL] This slide shows how future electricity emissions and energy prices change our recommendations.

  At today's grid factor, 42 of the 99 offices over the limit would pick a retrofit that meets it. With BERDO's projected factor, 35 to 37 of the remaining 81 do, depending on the energy price scenario.

  Changing energy prices alone didn't change the number of compliant owner picks. So BERDO's projected grid factor matters much more for compliance than the price scenarios we tested.
]

// ---- 10. answer: the case ----------------------------------------------------
// (the swarm of every option is a backup slide; its helpers stay here)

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

#s([Back to Farnsworth: cutting emissions also minimizes costs], stop: 4)[
  // one row per retrofit, top to bottom; demand-controlled ventilation shows the two views splitting
  #let opts = (
    (15, [Heat pump boiler]),
    (55, [LED lighting + heat pumps]),
    (21, [Air-handler recovery]),
    (20, [Demand-controlled ventilation]),
  )
  // same colors as the owner/society bars on the portfolio and Monte Carlo slides
  #let lenses = (
    ("financial", [Owner], c-blue),
    ("societal", [Society], green-edge),
  )
  #let ys = range(opts.len()).rev()
  #let saving(id, who) = float(
    case-results.find(r => r.upgrade_id == str(id) and r.perspective == who).savings_vs_no_upgrade_usd,
  )
  #let meets(id) = case-results.find(r => r.upgrade_id == str(id)).meets_standard_at_start == "true"
  #let swatch(c, t) = box(baseline: 1pt, circle(radius: 5pt, fill: c)) + h(4pt) + t
  #let label-box(t) = box(fill: white, inset: (x: 2pt, y: 1pt), text(size: 11pt, fill: ink, t))
  // $261k below a million, $1.26M above, with a true minus for losses
  #let usd(x) = {
    let a = calc.abs(x)
    let body = if a >= 1e6 { m2(a / 1e6) } else { "$" + str(calc.round(a / 1000)) + "k" }
    if x < 0 { "−" + body } else { body }
  }

  #grid(
    columns: (1.35fr, 1fr),
    column-gutter: 20pt,
    figure(
      {
        align(center, text(
          size: 11pt,
          lenses.map(((_, name, color)) => swatch(color, name)).join(h(10pt)),
        ))
        v(-2pt)
        show: lq.set-tick(inset: 0pt, outset: 0pt)
        chart(lq.diagram(
          width: 8.6cm,
          height: 5.3cm,
          xlim: (-480, 1680),
          ylim: (-1, opts.len() - 0.4),
          // every dot carries its value, so there is no x axis; the zero line stays
          xaxis: (hidden: true),
          yaxis: (
            ticks: ys.zip(opts.map(((id, name)) => align(right, [
              #name \ #text(size: 10pt, fill: muted)[#if meets(id) [meets 2030 limit] else [over 2030 limit]]
            ]))),
            subticks: none,
            mirror: none,
            stroke: none,
          ),
          grid: none,
          // zero line stops above its note
          lq.plot((0, 0), (-0.55, opts.len() - 0.4), stroke: 1pt + muted, mark: none),
          lq.place(0, -0.75, text(size: 10pt, fill: muted)[\$0 = no retrofit]),
          ..opts
            .zip(ys)
            .map((((id, _), y)) => {
              // plotted in $ thousands, labelled in dollars
              let (o, so) = lenses.map(((who, ..)) => saving(id, who))
              let (ox, sx) = (o / 1000, so / 1000)
              (
                lq.plot((ox, sx), (y, y), stroke: 3pt + rule, mark: none),
                lq.plot((ox,), (y,), stroke: none, mark: "o", mark-size: 10pt, color: c-blue),
                lq.plot((sx,), (y,), stroke: none, mark: "o", mark-size: 10pt, color: green-edge),
                // a white box lets the labels sit over the zero line
                lq.place(ox, y, align: right, pad(right: 7pt, label-box(usd(o)))),
                lq.place(sx, y, align: left, pad(left: 7pt, label-box(usd(so)))),
              )
            })
            .flatten(),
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
  [ZW] Back to 24 Farnsworth Street. The cheapest option for both the owner and society is a heat pump boiler with electric backup.

  It costs about 515 thousand dollars to install, but over 20 years it saves the owner 261 thousand dollars compared with doing nothing, and society about 1.26 million.

  On all four of these, society comes out further ahead than the owner. Demand-controlled ventilation, at the bottom, shows the two views splitting: it costs the owner about 84 thousand dollars but roughly breaks even for society, and it doesn't get Farnsworth under the limit.

  It also cuts projected 2030 emissions by about 56 percent, well under the limit. Here, owner and society line up. Across the portfolio, they often don't.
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
  [KT] Looking beyond Farnsworth, we find that, for all 81 offices exceeding the 2030 limit, investing in a retrofit is cheaper than doing nothing from both the owner's and society's perspectives.

  In fact, over 20 years, these investments could generate 39 million dollars in savings for building owners and 103 million dollars in savings for society.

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
      )
    },
  )
  #v(12pt)
  #takeaway[Stronger financial incentives could encourage compliance, but some buildings need more effective retrofit options.
  ]
]
#speaker-note[
  [KT] To answer that question, we looked at how high the compliance payment would need to be for a compliant retrofit to become the cheapest option for each building. This is what we call the break-even ACP.

  Even with no ACP, a compliant retrofit is cheapest for 29 offices. At today's 234 dollars a ton it's 35, and if we raised it to 1,000 dollars a ton it's 50.

  There's also another important detail. For 10 of these offices, none of the retrofits we evaluated actually meets the emissions limit. So, while incentives matter, some buildings simply need better retrofit options.
]

// ---- 13: Monte Carlo -------------------------------------------------------

// From dbt/analysis_outputs/monte_carlo_20yr (projected scenario, 5,000 draws, 81 offices):
// The no-upgrade option's probability_cheapest is averaged across offices for each perspective.
#let option-summary = csv(
  "../../dbt/analysis_outputs/monte_carlo_20yr/option_summary.csv",
  row-type: dictionary,
)
#let projected-no-upgrade = option-summary.filter(r => (
  r.scenario == "projected" and r.upgrade_id == "0"
))
#let retrofit-cheapest-share(rows) = 100 * (
  1 - rows.map(r => float(r.probability_cheapest)).sum() / rows.len()
)
#let financial-retrofit-share = retrofit-cheapest-share(
  projected-no-upgrade.filter(r => r.perspective == "financial"),
)
#let societal-retrofit-share = retrofit-cheapest-share(
  projected-no-upgrade.filter(r => r.perspective == "societal"),
)
#let least-cost-retrofit-share = if financial-retrofit-share < societal-retrofit-share {
  financial-retrofit-share
} else {
  societal-retrofit-share
}
#let projected-financial-buildings = csv(
  "../../dbt/analysis_outputs/monte_carlo_20yr/building_summary.csv",
  row-type: dictionary,
).filter(r => r.scenario == "projected" and r.perspective == "financial")
#let financial-regret-ratios = projected-financial-buildings.map(building => {
  let original-option = option-summary.find(option => (
    option.scenario == building.scenario
    and option.perspective == building.perspective
    and option.berdo_id == building.berdo_id
    and option.upgrade_id == building.original_upgrade_id
  ))
  100 * float(building.mean_regret_usd) / float(original-option.mean_global_cost_usd)
})
#let average-relative-regret = financial-regret-ratios.sum() / financial-regret-ratios.len()
#let highest-average-relative-regret = calc.max(..financial-regret-ratios)

#s([Retrofitting remains cheaper than no retrofit under uncertainty], stop: 5)[
  #let stability-bar(label, pct, color) = {
    text(size: 14pt)[#label: *#pct%* of draws]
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
      text(size: 16pt, weight: "bold", fill: navy)[Uncertainty analysis (5,000 draws per office)]
      v(6pt)
      set text(size: 13pt)
      table(
        columns: (auto, 1fr),
        align: (left, left),
        inset: (x: 6pt, y: 4pt),
        stroke: none,
        table.hline(stroke: 0.8pt),
        table.header([*Input*], [*Sampling method*]),
        table.hline(stroke: 0.5pt),
        [*Installation costs*], [Triangular, BTB cost ranges per technology],
        [*Energy prices*], [Triangular, shared percentile across fuels],
        [*Discount rates*], [Triangular, assumed 5–9% owner /#linebreak()1–3% society],
        [*Retrofit performance*], [Empirical sampling of signed LOO residuals],
        table.hline(stroke: 0.8pt),
      )
      v(4pt)
      text(
        size: 13pt,
        fill: ink-2,
      )[*Other assumptions:* We follow existing BERDO emissions standards, ACP rates, and projected electricity emissions factors without randomly varying them. Rebates are excluded.]
    },
    {
      text(size: 16pt, weight: "bold", fill: navy)[Original retrofit remains cheapest]
      v(4pt)
      stability-bar([Owner], 75, c-blue)
      v(4pt)
      stability-bar([Society], 80, green-edge)
      v(4pt)
      text(size: 16pt, weight: "bold", fill: navy)[Relative financial regret]
      v(4pt)
      text(size: 13pt)[Keeping the original retrofit adds *#calc.round(average-relative-regret, digits: 1)%* to costs on average across all offices. The highest average for an individual office is approximately *#calc.round(highest-average-relative-regret)%*.]
    },
  )

  #v(1fr)
  #takeaway[Some form of retrofit is cheaper than no retrofit in over *#calc.round(least-cost-retrofit-share, digits: 2)% of draws*, on average across offices.]
]
#speaker-note[
  [KL] To test the stability of our recommendations, we ran 5,000 simulations for each of the 81 offices. We used triangular distributions for installation costs, energy prices, and discount rates, and sampled prediction errors from our leave-one-out validation.

  Retrofitting remains the cheapest choice in virtually all simulations. The original retrofit recommendation remains cheapest in 75% of draws for owners and 80% for society. Even when the preferred retrofit changes, keeping our original recommendation adds only about 0.4% to owner costs on average.

  These results depend on our selected uncertainty ranges. Fuel prices are sampled together rather than independently, and performance uncertainty comes from simulated rather than real buildings.
]

// ---- limitations (Report 2, Limitations) ----------------------------------------

#s([Limitations of our analysis], stop: 5)[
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
      [119 of 416 offices report no emissions. Among excluded offices with available energy consumption data, about 57% exceed the limit (vs. 35% of the offices we analyzed), so 81 is likely low.],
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
  [ZW] A few things we can't account for. We've only validated against simulations, never a real retrofit. Our costs are benchmarks with no contractor quotes or Mass Save rebates (so heat pumps probably look pricier than they are). The match can't see HVAC systems, BERDO's grid factors could change, and we make one decision in 2027 with no budget or staging. And the offices we had to leave out look more likely to be over the limit, so 81 is probably low.
]

// ---- 14. Conclusion --------------------------------------------------------

#s([Data-driven retrofit recommendations can guide policy], stop: 5)[
  #let all-model-mae = float(loo.find(r => r.k == "all").mae_pp)
  #let matched-mae = float(loo.find(r => r.k == "20").mae_pp)
  #let mae-reduction = calc.round((1 - matched-mae / all-model-mae) * 100)
  #let owner-outcomes = outcomes.find(r => r.scenario == "20 yr, owner")
  #let at-risk-offices = (
    int(owner-outcomes.acp_only) + int(owner-outcomes.retrofit_over) + int(owner-outcomes.retrofit_compliant)
  )
  #let owner-compliant = int(owner-outcomes.retrofit_compliant)
  #let at-1000 = breakeven.filter(v => v <= 1000).len()
  #let no-option = stats.over_limit - breakeven.len()

  #let point(title, body) = {
    text(size: 15pt, weight: "bold", fill: navy)[#title]
    v(1pt)
    text(size: 13.5pt)[#body]
    v(4pt)
  }

  #grid(
    columns: (1fr, 1fr),
    column-gutter: 25pt,
    {
      text(size: 17pt, weight: "bold", fill: green-edge)[
        What we learned
      ]
      v(2pt)
      point(
        [Matching improves predictions],
        [Mean absolute prediction error fell about *#mae-reduction%* vs. pooling all eligible models.],
      )
      point(
        [Retrofitting can pay off],
        [About *\$39M* in modeled 20-year owner savings vs. no retrofit.],
      )
      point(
        [Today's incentives fall short],
        [The owner's cheapest option meets BERDO's 2030 limit for only *#owner-compliant* of *#at-risk-offices* at-risk offices.],
      )
    },
    {
      text(size: 17pt, weight: "bold", fill: navy)[
        What this means for Boston
      ]
      v(2pt)
      point(
        [Raising the ACP works slowly],
        [Even at *\$1,000/t*, only *#at-1000* of #stats.over_limit offices would pick a compliant retrofit.],
      )
      point(
        [Heat pump rebates could matter],
        [Heat pumps are most compliant picks, and our costs leave out Mass Save rebates.],
      )
      point(
        [Some offices need more options],
        [For *#no-option* offices, none of the retrofits we evaluated meets the limit.],
      )
    },
  )
  #v(1fr)
  #takeaway[
    Retrofits already pay off for owners. Getting them to retrofits that meet the limit takes more than today's ACP.
  ]
]
#speaker-note[
  [KT] So, what have we learned from all of this? From a data science perspective, our validation showed that matching buildings based on their physical and energy characteristics reduced prediction error by approximately 12% compared to pooling all eligible simulated buildings. It also improved our ability to identify whether a compliant retrofit exists.

  From a financial perspective, we found that retrofits can generate substantial long-term savings, but what's financially best for building owners doesn't always align with Boston's emissions targets.

  This is where policy becomes important. While increasing compliance payments could help, other incentives, such as heat pump rebates, are also worth exploring.

  Building on the limitations we just discussed, future work could validate our predictions against real retrofit outcomes, improve our matching methodology, and extend our analysis beyond office buildings.

  Ultimately, our approach can help inform both investment and policy decisions.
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
    image("img/IMG_4820.jpeg", width: 11.53846cm, height: 9cm, fit: "cover"), image("img/sweet-p.jpg", height: 9cm),
    text(size: 20pt, fill: navy)[*Mr. Bublik*, the 4th teammate],
    text(size: 20pt, fill: navy)[*Sweet P*, the fifth teammate],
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

// ---- backup (after the references): every Farnsworth option as a swarm -------------
// Left out unless compiled with `--input backup=true`, and in touying's appendix either way,
// so it never adds to the "n / total" slide count.

#show: appendix

#if sys.inputs.at("backup", default: "false") == "true" [
  #s([Backup: every Farnsworth option's 20-year cost], stop: 4, config: config-store(footer-right: [Backup]))[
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
            .map(r => (
              float(r.global_cost_mid_usd) / 1e6,
              r.meets_standard_at_start == "true",
              r.upgrade_id == "0",
              r.upgrade_id,
            ))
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
    #let leaders(at, ends) = ends.map(((ex, ey)) => lq.plot(
      (at.at(0), ex),
      (at.at(1), ey),
      mark: none,
      stroke: 0.7pt + ink-2,
    ))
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
    #let legend-dot(fill, stroke, label) = (
      box(baseline: 1pt, circle(radius: 4.5pt, fill: fill, stroke: stroke)) + h(4pt) + label
    )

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
    [ZW] (Backup, for questions about the other options.) Each dot is one option's 20-year cost, so further right costs more, with the owner on top and society below. Blue meets the 2030 limit, gray doesn't, and the open circle is doing nothing.

    Many options land near doing nothing, and insulation, solar and lighting don't get Farnsworth under the limit. In both views the cheapest is a heat pump boiler with electric backup: about 515 thousand dollars to install, saving the owner 261 thousand over 20 years and society about 1.26 million, while cutting projected 2030 emissions by 56 percent.

    Compliance isn't automatically cheap, though. The priciest compliant option, variable refrigerant flow heat pumps, costs the owner #musd(case-priciest-compliant("financial")), more than twice the heat pump boiler's #musd(case-cheapest("financial")). Geothermal is off the chart.

    Here, owner and society line up. Across the portfolio, they often don't.
  ]
]
