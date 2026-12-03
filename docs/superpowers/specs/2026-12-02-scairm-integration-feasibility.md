# SCAIRM integration feasibility for the Environmental Bowtie app

**Date:** 2026-12-02 (revised the same day after reading the full paper) · **App version assessed:** 5.7.0 · **Status:** research only, no code changed

## Bottom line

SCAIRM is the **Spatial Cumulative Assessment of Impact Risk for Management** (Piet et al. 2023, Wageningen Marine Research), confirmed by the user. It is a cumulative impact assessment method, not a risk-management process with stages. Two links to the original premise do exist. It takes its hazard definition from ISO 31000 (p. 2, 4). Separately, it cites the Cormier et al. bow-tie papers for how operational controls and measure effectiveness should be framed (p. 2, 6).

Having read the paper and its supplement, the scoring scheme is fully specified by five small lookup tables and four equations. A **non-spatial Impact Risk module is feasible at medium effort**; the calculation itself is small, and the cost sits in the new scores the app does not hold. The GES4SEAS Pressure2Eco tool (section 2a) can supply the ecosystem-component list and the pressure→component links, but not the Hazard scores, which remain the main gap. A spatially explicit SCAIRM remains out of scope for this app.

Four Baltic scoring workbooks supplied by the user (section 2b) use this same scheme and give a ready chain-level data format, a three-level dispersal table and a scoring team. They are an unfinished draft: Hazard is scored for at most five pressures per basin, the workbooks contain no formulas and no computed Impact Risk, and their Symphony-based vocabulary matches neither the SCAIRM lists nor the app's. The app's most useful first role is to compute and check what these workbooks cannot.

## 1. What SCAIRM is (verified against the paper)

Sources: `docs/Pietetal.pdf` (11 pages, main article only) and the publisher's supplementary file (SM0–SM4), which is not in that PDF. I downloaded it from https://ars.els-cdn.com/content/image/1-s2.0-S1470160X23012992-mmc1.docx and read it in full; a copy is at `docs/scairm/supplement/mmc1.docx`. The other files in that folder (`mmc1.pdf`, `mmc1.xlsx`, `mmc2.*`) are 189-byte "not found" error pages, not supplements, and can be deleted. Page numbers refer to the PDF; "SM" refers to the supplement.

| Earlier claim | Verdict | Evidence |
|---|---|---|
| Expansion, authors, journal | Correct | p. 1 |
| Impact chains link Activity → Pressure → Ecosystem Component | Correct. Activities are sectors subdivided into operations; only direct links, no food-web effects; components follow the MSFD | p. 2–3 |
| North Sea case holds "tens of thousands" of chains | Correct: 42,333 chains, 37 sectors (107 operations), 28 pressures, 5 ecosystem components | p. 3 |
| Impact Risk = Exposure × Effect Potential, per chain | Correct. IR is the relative loss in equilibrium abundance against an undisturbed state; a single chain cannot exceed 1 | p. 4–5, 8 |
| Exposure is built from Extent, Dispersal **and Frequency** | **Wrong.** Exposure uses Extent and Dispersal only, with 100% temporal overlap assumed. Frequency belongs to Effect Potential | p. 3–4, SM1 |
| Resistance = 1 − Hazard × Magnitude | **Incomplete.** That is the continuous case. The general form is (1 − H·M·B)^F | SM2 |
| Role of Frequency and Behaviour "unresolved" | **Resolved.** Both apply only to intermittent interactions (e.g. collision, trawling). Behaviour scales the likelihood of interaction; Frequency is a count of events per year and may exceed 1. For continuous interactions (e.g. contaminants) B = 1 and F = 1 | p. 4, SM2 |
| Depletion, recovery and Effect Potential equations | Correct | SM2 |
| IR is summed across chains; linear additivity | **Partly wrong.** Additive across activities within one pressure; combined across pressures as independent chances; averaged across components with equal weights | p. 3, 5, SM3 |
| Measures are represented as reduced extent or duration | Not in this paper (that is Tamis et al. 2024). The paper gives a decision tree by stressor type and measure type instead, with no reduction factors | p. 5–7, Table 1, Fig. 2 |
| Limits: biota only, negative impacts only, additive | Biota only and direct effects only are stated. "Negative only" is not stated here. The paper adds: results are precautionary and probably overestimates, and uncertainty is not quantified | p. 3, 8–9 |
| "No bow-tie or ISO 31000" | **Corrected.** No bow-tie procedure, but ISO 31000 defines Hazard, and Cormier et al. (2017, 2018, 2019) are cited for operational controls and measure effectiveness | p. 2, 4, 6 |
| No public code | Confirmed: "Data will be made available on request"; no code statement | p. 10 |

Other points worth knowing:

- Mixed data use (p. 3): Exposure has three tiers. With no data, use the Extent and Dispersal categories. With activity and component maps, use mapped overlap plus a dispersal buffer or score. With pressure and component maps, use the quantitative metrics of Piet et al. (2021). In the North Sea case 28% of chains used spatial distributions and under 1% used improved pressure–effect relationships (p. 8).
- The North Sea result is one integrated IR for the region, not a gridded map (p. 5).
- Management guidance (p. 6, Table 1, Fig. 2, Fig. 4) classifies each operation–pressure stressor as **preventable**, **inevitable** or **deliberate**, and measures as mitigation, remediation or restoration. Stressors are plotted by Exposure against Effect Potential. The paper states that missing information on measure effectiveness is the main gap (p. 9).

### References (all DOIs verified to exist; none retracted)

- Piet, G.J., Grundlehner, A., Jongbloed, R.H., Tamis, J.E., de Vries, P. (2023). SCAIRM: A spatial cumulative assessment of impact risk for management. *Ecological Indicators* 157, 111157. https://doi.org/10.1016/j.ecolind.2023.111157 (**full text and supplement read**)
- Piet, G.J., Tamis, J.E., Volwater, J.J.J., et al. (2021). A roadmap towards quantitative cumulative impact assessments: Every step of the way. *Science of the Total Environment* 784, 146847. https://doi.org/10.1016/j.scitotenv.2021.146847 (metadata only)
- Piet, G.J., Knights, A.M., Jongbloed, R.H., et al. (2017). Ecological risk assessments to guide decision-making: Methodology matters. *Environmental Science & Policy* 68, 1–9. https://doi.org/10.1016/j.envsci.2016.11.009 (abstract read)
- Knights, A.M., Piet, G.J., Jongbloed, R.H., et al. (2015). An exposure-effect approach for evaluating ecosystem-wide risks from human activities. *ICES Journal of Marine Science* 72, 1105–1115. https://doi.org/10.1093/icesjms/fsu245 (abstract read; the app's `knights_2015` entry names a different ODEMM paper, see the note below)
- Borgwardt, F., Robinson, L., Trauner, D., et al. (2019). Exploring variability in environmental impact risk from human activities across aquatic ecosystems. *Science of the Total Environment* 652, 1396–1408. https://doi.org/10.1016/j.scitotenv.2018.10.339 (metadata only; same title as the app's `borgwardt_2019` entry, but that entry's journal and DOI differ, see the note below)
- Jongbloed, R.H., Tamis, J.E., van der Wal, J.T., et al. (2023). Quick scan of cumulative impacts on the North Sea biodiversity. Wageningen Marine Research report. https://doi.org/10.18174/642357 (excerpts read)
- Bișinicu, E., Abaza, V., Boicenco, L., et al. (2024). Spatial Cumulative Assessment of Impact Risk-Implementing Ecosystem-Based Management for Enhanced Sustainability and Biodiversity in the Black Sea. *Sustainability* 16(11), 4449. https://doi.org/10.3390/su16114449 (methods read; an application)
- Tamis, J.E., Jongbloed, R.H., Rozemeijer, M.J.C., et al. (2024). Assessing the potential of multi-use to reduce cumulative impacts in the marine environment. *Frontiers in Marine Science* 11. https://doi.org/10.3389/fmars.2024.1420095 (methods read)

**Side finding, fixed (uncommitted): reference metadata in `KB_REFERENCES` was wrong.** Six of the seven entries with a DOI in `causal_knowledge_base.R` (and the matching list in `docs/USER_MANUAL.Rmd`) were wrong. Every replacement was checked against scite and doi.org.

| Key | Was | Problem | Now |
|---|---|---|---|
| `knights_2015` | "Setting an ecological baseline…", `10.1093/icesjms/fsv080` | Title not found anywhere; the DOI belongs to Goodsir et al. (2015) | Knights, Piet, Jongbloed et al. (2015), "An exposure-effect approach for evaluating ecosystem-wide risks from human activities", *ICES JMS* 72(3), `10.1093/icesjms/fsu245` |
| `borgwardt_2019` | *J. Environ. Manage.*, `10.1016/j.jenvman.2018.12.011` | DOI is a materials-chemistry paper | *Sci. Total Environ.* 652, `10.1016/j.scitotenv.2018.10.339` |
| `korpinen_2021` | *Frontiers in Marine Science*, `10.3389/fmars.2021.671872` | DOI does not resolve | *Ambio* 50(7), `10.1007/s13280-020-01482-x` |
| `knights_2013` | "Quantifying the effects… ODEMM framework", `10.1890/12-0249.1` | Title not found; DOI does not resolve | "Identifying common pressure pathways…", *Ecol. Appl.* 23(4), `10.1890/12-1137.1` (same authors) |
| `judd_2015` | "An Environmental Risk Framework…", *ICES JMS*, `10.1093/icesjms/fsu232` | Title not found; DOI is Gibbs & Browman (2015) | "An effective set of principles for practical implementation of marine cumulative effects assessment", *Environ. Sci. Policy* 54, `10.1016/j.envsci.2015.07.008` (same authors) |
| `stelzenmuller_2018` | `10.1016/j.scitotenv.2017.06.025` | DOI is a river-fish paper; title correct | `10.1016/j.scitotenv.2017.08.289` |

`halpern_2015` (`10.1038/ncomms8615`) was already correct. For `knights_2013` and `judd_2015` the stored title did not exist, so the fix substitutes the verified paper by the same authors and year. Whether that is the paper the knowledge-base links were actually drawn from still needs a domain check.

### Local documents

Apart from the paper the user has now saved at `docs/Pietetal.pdf`, no mention of "SCAIRM", "Spatial Cumulative Assessment" or "Impact Risk" was found in:

- `bowtie_app` source and docs (`.R`, `.r`, `.md`, `.txt`, `.json`)
- 41 Office files (top level only) in `MARBEFES\BowTies`, `MARBEFES\ECSA2026`, `BowTie\Presentation` and `Marine-SABRES\SESToolbox\MarineSABRES_SES_Shiny\docs`
- text files in `Marine-SABRES\SESPy\LITERATURE` and `Marine-SABRES\MosaicSES`
- file and folder names containing "SCAIRM" or "WGCEAM" anywhere under the `HORIZON_EUROPE` parent (names only)

**Not scanned:** other PDFs, subfolders of the folders above, and the contents of other sibling project folders.

## 2. SCAIRM scoring scheme (verified)

All scores are fractions between 0 and 1 in the calculation; the supplement prints them as percentages.

**Extent** (overlap of activity and ecosystem component) and **Dispersal** (pressure-specific spread), Table SM1.1:

| Extent category | Score | | Dispersal category | Score |
|---|---|---|---|---|
| No overlap | 0 | | None | 0 |
| Trace | 0.01 | | Moderate | 0.05 |
| Site | 0.03 | | High | 0.15 |
| Local | 0.37 | | | |
| Widespread patchy | 0.67 | | | |
| Widespread even | 1.00 | | | |

**Hazard** (relative depletion from one interaction at maximum magnitude, Table SM1.2) and **Magnitude** (average strength where pressure and component co-occur, relative to the maximum, Table SM1.3):

| Hazard category | Score | | Magnitude category | Score |
|---|---|---|---|---|
| Negligible | 0.00001 printed; 0.0001 used (see note) | | Very low | 0.001 |
| Sublethal low | 0.001 | | Low | 0.01 |
| Sublethal high | 0.01 | | Medium | 0.10 |
| Lethal low | 0.10 | | High | 0.50 |
| Lethal high | 1.00 (0.9999 in effect, see note) | | Maximum | 1.00 |

**Behaviour** (likelihood of interaction, intermittent only), Figure SM1.4:

| Category | Score | Reached when |
|---|---|---|
| Very low | 0.005 | Receptor is faster than the stressor, detects it, is neither targeted nor attracted, and "Vertical extent?" is answered yes |
| Low | 0.05 | As above, but "Vertical extent?" is answered no |
| Moderate | 0.50 | Receptor detects the stressor but is targeted or attracted; or is slower or cannot detect it, and "Vertical extent?" is answered yes |
| High | 1.00 | Receptor is slower than the stressor or cannot detect it, and "Vertical extent?" is answered no |

The figure is a decision tree whose branch factors multiply (0.5 for detection, 0.1 for not attracted, 0.1 or 0.5 for partial vertical extent). The figure does not spell out the "Vertical extent?" question. A yes lowers the score, so it appears to mean that the receptor's vertical range extends beyond the stressor, which is the reverse of the wording on p. 4 ("does the stressor cover the full vertical extent of the receptor?"). Confirm with the authors before coding it.

**Frequency** (intermittent only): a count of interaction events per year, any positive number. The supplement illustrates 0.1, 1 and 10.

**Resilience** (years to recovery, by ecosystem component, Table SM1.6, adopted from Knights et al. 2015):

| Recovery class | Years | Ecosystem components |
|---|---|---|
| High | 1 | Littoral rock and other hard substrata; littoral sediment; pelagic water column |
| Moderate | 6 | Circalittoral rock; infralittoral rock; sublittoral sediment |
| Low | 55 | Birds; deep-sea bed; fish and cephalopods; mammals; reptiles |
| None | 100 | (no component listed) |

**Equations** (SM1–SM3). The text extraction lost fraction bars, superscripts and the sum and product signs. Equations 1 and 2 were confirmed numerically against the tables; equations 3 and 4 and the aggregation rules were reconstructed from the surrounding prose and the derivation, so compare them with the original layout once:

1. Exposure = Extent + Dispersal − Extent × Dispersal
2. Resistance = (1 − H × M × B)^F, with B = 1 and F = 1 for continuous interactions
3. Depletion rate r_d = ln(1 / Resistance); recovery rate r_r = ln(50) / Resilience years
4. Effect Potential = r_d / (r_r + r_d); Impact Risk = Exposure × Effect Potential

**Aggregation** (SM3):

- Per component and pressure: sum over activities and operations.
- Per component: 1 − ∏ over pressures of (1 − IR per pressure).
- Ecosystem: mean over components, equal weights.
- There is no normalisation. Results are reported as IR per component and as each stressor's percentage share of total IR (p. 6, SM4). An aggregate above 1 for one pressure and component is treated as a sign that a score is too high and triggers a review of the lowest-confidence scores (p. 8).

**Worked example.** Local extent with moderate dispersal gives Exposure 0.40. Lethal-low hazard at high magnitude, continuous, gives Resistance 0.95 and r_d = 0.051. For fish (55 years) r_r = 0.071, so Effect Potential = 0.42 and IR = 0.17.

**Three inconsistencies inside the supplement, to raise with the authors:**

- High dispersal: the text says it was set to 0.37, but Table SM1.1 uses 0.15 and its cells only reproduce with 0.15.
- Negligible hazard: Table SM1.2 prints 0.001%, but Table SM1.5 prints 0.01% and its cells only reproduce with 0.01% (0.0001).
- Lethal high: Table SM1.5 shows Resistance 0.01% at maximum magnitude and 50.01% at high magnitude, not 0 and 50.00%. This is consistent with a lethal-high hazard of about 0.9999 rather than 1, which is not stated.

Checks run: all 18 cells of Table SM1.1 reproduce from equation 1. Of 20 cells of Table SM1.5 recomputed from equation 2 (with negligible hazard 0.0001 and lethal high 0.9999), 18 match to two decimals; the other two (both printed 50.01) compute to 50.005, on the rounding boundary.

## 2a. GES4SEAS Pressure2Eco tool

Examined 2026-12-02 at https://sf-apps.thuenen.de/GES4SEAS/Pressure2Eco/ (version 1.5), read-only, all seven tabs.

**What it is.** An R Shiny "Pathway Finder" from the Thünen Institute for preparing a cumulative effects assessment. The user ticks the activity, pressure and ecosystem-component layers they hold; the app shows the linkages (chord diagram, Sankey), lists missing pressures and activities, scores data completeness, grids non-dispersive pressure layers from uploaded spatial files, and checks temporal overlap. It does **not** calculate Impact Risk.

**Maintainer and sources.** Developed by Juan Camilo Cubillos (contact: juan.cubillos@thuenen.de) with Vanessa Stelzenmüller and Jennifer Rehren, Marine Spatial Management Group, Thünen Institute. Gerjan Piet and Jacqueline Tamis (Wageningen) advised on the SCAIRM frameworks; AZTI on the MSFD one. Funded by GES4SEAS (grant 101059877). The SCAIRM data are attributed to Piet et al. (2023) and to a "SCAIRM Cookbook (submitted)", which I could not find online. No GitHub repository, licence statement or API was found; the Thünen legal notice linked from the app could not be opened (redirect loop), so its terms are unread. The Zenodo records named in a GES4SEAS news item belong to a different project tool (SEAS4GES, CC BY 4.0), not to Pressure2Eco.

**Data model.** Five selectable linkage frameworks, each a list of activities, pressures and components plus two binary link tables:

| Framework | Activities | Pressures | Components | Pressure→component links (1s / cells) |
|---|---|---|---|---|
| MSFD_Guidance_2022 | 25 | 16 | 34 | 169 / 544 |
| SCAIRM | 114 (in 14 groups) | 28 | 42 | 970 / 1,176 |
| MSFD_SCAIRM | 114 | 28 | 42 | 970 / 1,176 |
| ODEMM | 127 | 25 | 17 | 217 / 425 |
| HELCOM | 77 | 32 | 47 | 658 / 1,504 |

SCAIRM and MSFD_SCAIRM hold the same 114 operations, 28 pressures and 42 components (the downloaded activity lists are identical). They differ in grouping: SCAIRM files operations under 14 sector groups and pressures under 3 groups, whereas MSFD_SCAIRM files the same operations under 32 MSFD activity names ("Agriculture", "Extraction of salt", "Transport — shipping" and so on) and the same pressures under 16 MSFD pressure names, one of them "Uncategorized". **MSFD_SCAIRM is therefore a ready crosswalk between SCAIRM's vocabulary and the MSFD names this app already uses.**

**SCAIRM parameters it exposes:**

- Activity→pressure and pressure→component linkages: yes, binary (present or absent).
- Dispersal: only a two-class label per pressure, dispersive (D) or non-dispersive (ND), not SCAIRM's None / Moderate / High. The labels sit on SCAIRM's 28 pressures. I recovered a label for 23 of them from one export; one carries a mixed "D/ND" label and the rest were not shown. For example abrasion, extraction of flora and fauna, substrate extraction and total habitat loss are ND; contaminants, nutrients, noise, litter and non-indigenous species are D.
- Extent, Hazard, Magnitude, Behaviour, Frequency, Resilience and Impact Risk: **none**. The "sensitivity matrix" is the binary link table; users may overwrite it with their own numbers between 0 and 1.

**Vocabulary compared with Piet et al. (2023).**

- Pressures: 28, the same number as supplement Table SM4.2 and largely the same names; a few are worded differently (for example "Extraction of flora and/or fauna" for "Extraction of living resources").
- Activities: 114 operations against the paper's 107; the names largely match the operations in Table SM4.1. The additions appear to be MSFD-named items with no row in that table, such as freshwater aquaculture, fish and shellfish processing, marine plant harvesting, extraction of salt, extraction of water and air transport; I did not reconcile the two lists line by line.
- Components: 42 against the 11 of Table SM1.6 and the 5 groups used in the paper. They are a finer, MSFD-aligned breakdown of the same groups: 22 benthic broad habitats (littoral to abyssal, by substrate), 4 pelagic habitats, 5 bird groups, 4 fish groups, 2 cephalopod groups, 4 mammal groups and turtles. Resilience years from Table SM1.6 can be assigned by group, but the offshore circalittoral and bathyal habitats have no exact row there.
- The MSFD_Guidance_2022 framework uses activity and pressure names that are almost word for word those in this app's `CAUSES.xlsx`. Its component list, however, mixes biota with assessment elements such as "Contaminants in seafood" and "Impulsive sound in water".
- The HELCOM framework has Baltic-specific components, including coastal lagoons (1150), estuaries, Zostera, Fucus, Mytilus, cod, herring, sprat, flounder and perch recruitment areas.

**Download.** CSV only, through buttons that generate session-specific links: the pressure × component matrix per framework ("sensitivity template", semicolon-separated), an activity list per framework, and gap tables. The "Nested CSV" button for the activity→pressure hierarchy was disabled in my session, so I did not capture the activity→pressure links as data; they are shown in the expandable table and the Sankey. Some exported text has character-encoding damage, and one table returned a server error when every layer was selected. Copies of what I downloaded are in `docs/scairm/pressure2eco/`.

**What it means for this plan.**

- **Blocker 2 is half resolved.** The receptor vocabulary and the pressure→component links now have a ready source that the SCAIRM authors advised on. Hazard scores are still missing, and dispersal is only two-class in this tool (a three-level candidate table turned up later, section 2b).
- **It tells us where Hazard is needed:** 970 pressure–component pairs at full detail, or at most 28 × 7 = 196 if scored by component group.
- **Component list.** The 42-component SCAIRM list, shown at its 7 groups by default, is a better choice than Table SM1.6: it is the list the tool carries under the SCAIRM name and it aligns with the MSFD. For Curonian Lagoon and other Baltic cases the HELCOM list fits the habitats better, but it is not a SCAIRM list.
- **Import route.** Use MSFD_SCAIRM: it brings SCAIRM's components and links together with the MSFD group names, so the crosswalk to the app's level-2 activities and pressures is largely supplied. What remains manual is small: the "Uncategorized" pressures, and the app's climate, indicator and level-3 rows, which have no counterpart. MSFD_Guidance_2022 is an alternative with a mixed component list.
- **Redistribution needs permission.** With no licence stated, bundling these tables in the app should be cleared with Thünen and Wageningen. Linking to the tool from the help page needs no permission.
- **The scores may exist.** The cited SCAIRM Cookbook and the Wageningen chain database are the likely homes of Hazard and three-level Dispersal scores. Asking for them is now the single most valuable step.

## 2b. Baltic SCAIRM scoring workbooks

Four workbooks in `SCAIRM/` ("Template pressures_ec_Central_Baltic", "_Riga", "_Southern", "_bothnia") hold a SCAIRM scoring exercise in progress for four Baltic basins. They were read with Python only and not changed. Scripts and outputs are in the session scratchpad, not the repository.

**What they are.** One scoring row per sector × pressure × ecosystem component, with the seven SCAIRM inputs and six output columns. They are a working draft: Extent and Dispersal are filled for 15% to 44% of the rows, and the other five inputs for the first one to three sectors only.

**Provenance.** The files look like Google Sheets exports: no application or author properties, package parts typical of Google's exporter, comment threads with ids, and the same creation stamp (2025-07-22) in all four. A custom property in the Central file (the only one I opened for this) carries a Templafy tenant id "auoffice", which may point to an Aarhus University Office template; that is an inference. Cell comments are signed by three scorers, dated 13 May to 22 June 2026. No project name appears. Pressures and components come from two wheels embedded as images, "Symphony pressures" (41 pressures in 12 themes) and "Symphony nature values" (components in seven groups).

**Formulas.** There are none. No sheet in any workbook contains a formula, and Exposure, Resistance, Recovery rate, Depletion rate, Effect Potential and Impact Risk are empty everywhere (one stray "6" in Riga). So there is nothing cached to compare against. Impact Risk has to be computed outside the workbook, which is exactly what option C would do.

| Basin | Sheets | `scoring_cleaned` rows | = pairs × components | Extent + Dispersal filled | All inputs filled | Pressures fully scored |
|---|---|---|---|---|---|---|
| Central Baltic | pressures, Ecosystem components, scoring, Scoring_cleaned, Scoring Instructions, Sheet3 | 5,141 | 97 × 53 | 2,264 (44%) | 262 (5%) | 5: turbidity and habitat loss from sand extraction, phosphorus, nitrogen and anoxia background |
| Gulf of Riga | pressures, Ecosystem components, scoring, Sheet1, Copy of scoring, scoring_cleaned | 3,384 | 72 × 47 | 500 (15%) | 94 (3%) | 2: sand extraction pressures |
| Southern Baltic | pressures, Ecosystem components, scoring, scoring_cleaned | 5,060 | 92 × 55 | 1,594 (32%) | 0 | none: no Hazard, Behaviour or Resilience at all |
| Bothnia | pressures, Ecosystem components, Instructions, scoring, Scoring_cleaned | 4,420 | 85 × 52 | 1,734 (39%) | 102 (2%) | 2: sand extraction pressures |

**Scales used.** The embedded lookup tables match Piet et al. (2023), with four parameters stored as percent.

| Parameter | Workbook categories and stored values | Piet et al. value | Deviation |
|---|---|---|---|
| Extent | Exogenous 0, Trace 1, Site 3, Local 37, Widespread patchy 67, Widespread even 100 (percent) | 0, 0.01, 0.03, 0.37, 0.67, 1.00 | "Exogenous" replaces "No overlap": the activity is outside the component's area but its pressure arrives by dispersal. Off-scale: 2 (8 Riga rows), "?" (1 Southern row) |
| Dispersal | None 0, Moderate 5, High 15 (percent) | 0, 0.05, 0.15 | None. Confirms 0.15 for High, the table value, against the 0.37 in the paper's text |
| Frequency | Count per year; "NA" where the interaction is continuous | Count per year | Values used are 30, 50, 100 and 0, one constant per pressure. Bothnia has 0 on every fully scored row. The meaning of these numbers is unclear |
| Hazard | Negligible 0.001, Sublethal low 0.1, Sublethal high 1, Lethal low 10, Lethal high 100 (percent) | 0.00001, 0.001, 0.01, 0.10, 1.00 | Scale matches the printed table. But **0.01 is entered in 161 cells** (Central 92, Riga 64, Bothnia 5) and is not on the scale |
| Magnitude | Very low 0.1, Low 1, Medium 10, High 50, Maximum 100 (percent) | 0.001, 0.01, 0.10, 0.50, 1.00 | None. Off-scale: 0 (9 Southern rows) |
| Behaviour | 0.005, 0.05, 0.5, 1 (fraction); the decision tree is embedded as an image | Same | None. The image is Fig. SM1.4 |
| Resilience | Years: High 1, Moderate 6, Low 55, None 100, with a copy of Table SM1.6 | Same | Scored per row, not per component (see quality) |

The Hazard value 0.01 has two readings. As percent it is 0.0001, the negligible value the paper's Table SM1.5 actually used. As a fraction typed from the paper it is "Sublethal high". On the rows scored so far this choice alone barely moves Impact Risk, because those cells sit with low Magnitude. The wider worry is that some scorers typed the paper's fractions throughout: Hazard and Magnitude values of 0.1 and 1 are valid on both scales. That reading does change the results (last column below).

**A three-level dispersal table exists.** The Riga and Bothnia instructions classify 27 of the 28 SCAIRM pressures (radionuclides is absent) as High, Moderate or None. The table carries no source. It is consistent with the 22 dispersive / non-dispersive labels recovered from Pressure2Eco for the same pressures: 21 agree outright, and extraction of flora and fauna is labelled both "D/ND*" and "ND*" there. I did not find what the asterisk means. High: ghost nets, genetically modified species, non-indigenous species, non-synthetic and synthetic compounds, microplastics, translocations. None: abrasion, barrier to movement, collision, extraction of flora and fauna, substrate extraction, total habitat loss. Moderate: the rest; hydrological change is marked in both columns.

**Vocabularies.**

- **Activities:** 16 sectors plus "Climate change", 19 distinct labels across basins. The sector names are not the Pressure2Eco activity names.
- **Pressures:** 39 to 50 per basin, 66 distinct spellings across basins, of which 25 occur in all four. They are Symphony layers that name the source ("Turbidity sand extraction", "Noise 125 Hz shipping"), plus additions such as parasites, disease, seal hunt and migration barriers.
- **Baltic-specific items:** "background" pressures (nitrogen, phosphorus, anoxia, heavy metals, synthetic toxins), listed under up to seven sectors, and scenario pressures ("Temperature increase 2050", "Ocean acidification 2050"). Central also has a pseudo-sector "Agriculture run-off overall derived effect" that carries anoxia.
- **Components:** 47 to 55 per basin in seven groups (Fish, Fish Function, Bird, Plant, Habitat, Mammal, Reef habitat), 75 distinct spellings, 31 in all four. The Symphony wheel supplies the core (four fish, three fish functions, three birds, seagrass, 13 habitats, six mammals, four reefs); the teams added more fish species, bird feeding groups, vegetation, lagoons, estuaries and reed.
- **Overlap with other lists:** no pressure or component name matches the SCAIRM lists in Pressure2Eco exactly (0 of 28, 0 of 42), and none matches the app's `CAUSES.xlsx` (0 of 36 pressures, 0 of 53 activities; the only shared label is "Climate change", a sector here and a pressure heading in the app). A manual crosswalk is needed. The component list is closest in kind to the HELCOM framework in Pressure2Eco (species and Baltic habitats); that comparison rests on my notes from the tool, not on downloaded data.
- The distinct counts are inflated by typos ("seegrass", "bacground", "Habit loss").

**Quality.**

- **Resilience is not treated as a property of the component.** In Central it follows the pressure (1 year for sand extraction, 55 for nutrients), so herring carries 1, 6 and 55. In Riga `scoring_cleaned` it is 1 on all 94 fully scored rows, cod included. Only Bothnia follows Table SM1.6.
- **Exposure can be zero by construction:** Extent 0 with Dispersal 0 on 226 Central, 249 Bothnia and 101 Southern rows, which contradicts the definition of "Exogenous".
- **Dispersal is nearly a property of the pressure** (one value for 30 of 33 pressures in Central), but basins disagree: gillnet and pelagic trawl catch are 15 in Riga and 0 elsewhere.
- **Sheets disagree.** In Central, Southern and Bothnia the cleaned sheet matches the raw one apart from corrected spellings, as far as checked. In Riga it does not: `scoring_cleaned` has 611 scored rows against 1,739 in `scoring`, and `Copy of scoring` holds 254 fully scored rows against 94. Of those 254, 113 have no sector label and anoxia appears as two separate score sets. Raw sheets also contain working text ("DELETE", "LEAVE OUT", "repeated").
- No duplicate sector–pressure–component keys in any cleaned sheet.
- **Double counting risk:** half the pressures sit under more than one sector. If each copy is scored in full, SM3 sums them.

**Recomputed Impact Risk (demonstration only).** Computed with the section 2 equations and SM3 aggregation, values divided by 100 where stored as percent, "NA" or blank Frequency read as continuous. These cover two to five pressures per basin, so they show that the pipeline works; they are not basin results.

| Basin and sheet | Chains | Highest chains | Highest components (aggregated) | Ecosystem mean | Mean if every Hazard value ≤ 1 was typed as a fraction |
|---|---|---|---|---|---|
| Central, `Scoring_cleaned` | 262 | Anoxia background on soft bottom deep 0.93; on flounder and soft bottom aphotic 0.64; on cod 0.48; on lagoons, eel migration, seagrass, other vegetation and soft bottom photic 0.40; on macroalgae 0.08 | Soft bottom deep 0.93, soft bottom aphotic 0.64, flounder 0.64, cod 0.48, seagrass 0.42 | 0.12 over 53 | 0.34; seagrass, soft bottom photic and lagoons rise to 0.90, driven by nitrogen and phosphorus cells with Hazard 1 |
| Riga, `Copy of scoring` | 254 | Anoxia background on soft bottom deep 0.63; on cod 0.47; on lagoons, eel migration, grazers, seagrass and soft bottom photic 0.37 | Soft bottom deep 0.63, cod 0.47, seagrass 0.41, lagoons 0.39, soft bottom photic 0.39 | 0.08 over 48 (one is the typo "Macroalgea") | 0.29 |
| Riga, `scoring_cleaned` | 94 | Habitat loss from sand extraction on seagrass, other vegetation, macroalgae and rough bottom photic 0.03 | Same four at 0.03 | 0.004 over 47 | 0.004 |
| Bothnia, `Scoring_cleaned` | 102 | All 0, because Frequency is 0 | All 0 | 0 | 0. Read as continuous instead, the maximum is 0.05 |
| Southern | 0 | Not computable | | | |

In all cases anoxia dominates; sand extraction contributes almost nothing because its Extent is Trace or Site. No pressure–component sum exceeds 1. Reading Frequency as continuous throughout changes the Central mean from 0.12 to 0.14. Reading only the 0.01 cells as fractions leaves every mean within 0.001.

**Validator and calculator (built, uncommitted).** `scairm_workbook.R` (pure R, no Shiny) reads a cleaned scoring sheet, converts units per column and validates against the paper's scales. It computes per-chain Impact Risk and the SM3 aggregation. `scairm_workbook_cli.R` writes issues, chains and the component ranking to CSV. Tests are in `tests/testthat/test-scairm-workbook.R`; their expected values are hand-computed from the formulas, and the real-workbook checks skip when `SCAIRM/` is absent. It reproduces the Python chain counts exactly (Central 262, Riga 94, Bothnia 102).

The same check is a page in the app: **SCAIRM Workbook Check** under Advanced Analysis (`server_modules/scairm_module.R`, branch `feat/scairm-workbook`, uncommitted). It handles upload, a sheet picker and the Hazard-units choice, and shows the summary, component ranking, issues and scored chains, each downloadable as CSV. It is standalone and does not touch the bowtie data, and it is English-only for now.

One deliberate difference from the figures above: the Python run clamped Hazard at 0.9999, so a chain with H = M = 1 got Resistance 1e-4 and EP 0.934. The R module follows the paper, where Resistance 0 gives EP = 1. That raises Central soft bottom deep from 0.93 to 1.00 and Riga (`Copy of scoring`) soft bottom deep from 0.63 to 0.67. `resistance_floor = 1e-4` reproduces the clamped value.

Validator findings per basin:

| Basin, sheet | Errors | Warnings |
|---|---|---|
| Central, `Scoring_cleaned` | 52 Hazard cells off scale (0.001 read as a percentage) | 53 components with more than one Resilience value |
| Riga, `scoring_cleaned` | 8 Extent cells off scale | 7 Frequency = 0; 34 components with several Resilience values. The 44 rows with Hazard but no Dispersal are not computed. |
| Riga, `Copy of scoring` | 36 Hazard and 8 Extent off scale; 1 each for Behaviour, Resilience and a non-numeric Extent | 47 Frequency = 0; 47 components with several Resilience values; blank activity labels on 1,584 rows and some blank component labels |
| Bothnia | 38 Hazard cells off scale | All 102 scored rows have Frequency 0 |
| Southern | 9 Magnitude cells off scale; 1 non-numeric Extent | Nothing computable |

**What it means for this plan.**

- **Blocker 2 is not resolved, but it now has an owner and a format.** Hazard is scored for five pressures in Central, two in Riga and Bothnia and none in Southern. A scoring team exists and is working through the sectors.
- **A candidate three-level dispersal table exists** for 27 SCAIRM pressures. Its source should be confirmed (probably the SCAIRM Cookbook), and the Symphony pressures need mapping onto it.
- **The app can supply what the workbooks lack:** the calculation, validation of entries against the allowed categories, and aggregation. That is a concrete use for option C.
- **This is a second import format for option E,** separate from Pressure2Eco. There is no evidence these files are Pressure2Eco templates: that tool exports a pressure × component presence matrix and an activity presence list as CSV, with SCAIRM vocabularies. They share the method and the pressure list used in the dispersal table.
- **Proposed import schema.** One long table per basin: `basin, sector, pressure, ec_group, ec, extent, dispersal, mechanism, frequency, hazard, magnitude, behaviour, resilience_years, note, source_sheet`. Store categories, convert percent to fractions on import, reject off-scale values. The five tables of option C are then derived views:

| Planned table | Workbook source | Issue |
|---|---|---|
| Extent per activity × component | `Extent` per chain | Finer in the workbook (also varies by pressure); keep at chain level |
| Dispersal and mechanism per pressure | `Dispersal`; mechanism from `Frequency` = "NA" or a number | Take the single value per pressure; flag the few conflicts |
| Magnitude per activity × pressure | `Magnitude` per chain | Keep at chain level, collapse where constant |
| Hazard per pressure × component | `Hazard` | Settle the 0.01 reading first |
| Resilience per component | `Resilience` per chain | Conflicts with the method; keep at chain level and flag, or harmonise to Table SM1.6 |

## 3. Concept mapping

| SCAIRM element | Current app equivalent | Gap |
|---|---|---|
| Activity (sector → operation) | `CAUSES.xlsx` Activities (53 items, 3 levels) | Small: no operation level |
| Pressure (28 in the North Sea case) | `CAUSES.xlsx` Pressures (36 items) | Small: crosswalk needed; the P4 climate "indicator" rows have no SCAIRM counterpart |
| Ecosystem component | Nothing. `CONSEQUENCES.xlsx` holds ecosystem services, economy and society | **Missing**, but available from Pressure2Eco (42 components in 7 groups; section 2a) |
| Activity→Pressure linkage | `KB_ACTIVITY_PRESSURE` (106 links) | None |
| Pressure→Component linkage | `KB_PRESSURE_CONSEQUENCE` (62 links) targets consequences | **Missing**, but available as a binary matrix from Pressure2Eco |
| Extent | `spatial_extent` 1–5 on activity–pressure links | Partial: geographic scale of the activity, not overlap with a component |
| Dispersal | None | **Missing** (one score per pressure). Pressure2Eco gives a two-class seed for most of SCAIRM's 28 pressures |
| Hazard | None; `severity` 1–5 is the "catch-all" term the paper criticises (p. 9) | **Missing** (per pressure and component) |
| Magnitude | `severity` is the nearest field | Partial |
| Interaction mechanism, Behaviour, Frequency | `frequency` 1–5 (rare … continuous) | Partial: ordinal, no event counts; no behaviour field |
| Resilience (years) | `recovery_years_min/max` on pressure–consequence links | Partial: keyed to pressure, not component |
| Persistence | `persistence` 1–5 | Not used in SCAIRM's equations |
| Impact Risk | `calculate_odemm_risk()` is an unweighted mean, called only from tests; operative risk is Likelihood × Severity | **Missing** |
| Aggregation across chains | None | **Missing** |
| Chain-level storage | `connection_properties` from connection review; the main data frame recycles vectors, so its rows are not chains | Partial |
| Confidence per score | `confidence` in the knowledge base and review slider | None |
| Stressor type (preventable / inevitable / deliberate) | None | **Missing**, cheap to add |
| Measures | `KB_CONTROL_PRESSURE` (133 links, `effectiveness`), preventive and protective controls | Partial: no link to the parameter a measure changes |
| Spatial layers | None | **Missing** |
| Central problem, escalation factors, societal consequences | Core of the app | Outside SCAIRM |

### Proposed mapping of existing ODEMM fields onto SCAIRM

| App field | SCAIRM parameter | Proposed default | Fidelity |
|---|---|---|---|
| `spatial_extent` 1 site | Extent | Site, 0.03 | Label match only |
| `spatial_extent` 2 local | Extent | Local, 0.37 | Label match only: the app scores geographic scale, SCAIRM scores overlap with the component |
| `spatial_extent` 3 subregional, 4 regional | Extent | Widespread patchy, 0.67 | Coarse: two app levels collapse into one |
| `spatial_extent` 5 widespread | Extent | Widespread even, 1.00 | Label match only |
| `frequency` 5 continuous | Mechanism | Continuous (B = 1, F = 1) | Reasonable as a seed; mechanism is really a property of the pressure |
| `frequency` 1 rare / 2 occasional / 3 seasonal / 4 regular | Frequency (events per year) | 0.1 / 1 / 4 / 12 | **Assumption.** The app's labels carry no counts; only 0.1 and 1 are anchored in the supplement |
| `severity` 1–5 | Magnitude | Very low 0.001 / Low 0.01 / Medium 0.10 / High 0.50 / Maximum 1.00 | Moderate. Severity sits on the activity–pressure link, where Magnitude belongs; it cannot also supply Hazard |
| `recovery_years_max` | Resilience | Use only as an override; default to the Table SM1.6 value for the component | Low: SCAIRM's recovery is a property of the component |
| `persistence` | none | Keep for display and for prioritising measures ("certainly if persistent", Table 1) | Not mapped |
| `confidence` | confidence in scores | Carry through | Good |
| none | Dispersal | Seed from the three-level table in the Baltic workbooks (section 2b), which covers 27 of the 28 SCAIRM pressures and is consistent with the Pressure2Eco classes. Its source is unconfirmed. Radionuclides and the hydrological-change double entry need a decision | Candidate values, to be confirmed |
| none | Hazard | New: five-level score for each linked pressure–component pair (970 pairs at full detail, at most 196 by component group). For Baltic cases the workbooks hold a first few hundred scores in their own vocabulary | New expert input; the largest task |
| none | Behaviour | Default 1.00 (precautionary), editable | New, optional |

**Sensitivity to the Frequency default.** In the worked example, treating the interaction as intermittent with B = 1 gives IR 0.03 at 0.1 events per year, 0.17 at 1, 0.30 at 4 and 0.36 at 12. The assumed counts move the result by an order of magnitude, which is why they need sign-off.

The mapping has not been test-run on the 106 knowledge-base links.

So three of the five existing fields map usefully (extent, frequency, severity→magnitude), one is replaced by SCAIRM's own table (recovery) and one is unused (persistence). The mapped values are defaults for expert review, not equivalents.

## 4. Integration options (re-assessed)

| # | Option | Effort | Files likely affected | Risks | Impact on tests / vocabulary / Bayesian network |
|---|---|---|---|---|---|
| A | **Labelling and export.** SCAIRM references, help page, "impact chain" sheet in the Excel export | S | `causal_knowledge_base.R`, `server_modules/help_module.R`, `guided_workflow_export.R`, `translations_data.R` | Low | Additive tests only |
| B | **Surface existing ODEMM scores** in connection review and link-risk views, with the SCAIRM category beside each | S–M | `guided_workflow_connection_review.R`, `server_modules/link_risk_module.R` | Scores exist only for knowledge-base pairs | New `connection_properties` columns need autosave and load migration |
| C | **Non-spatial Impact Risk module.** Component vocabulary, long-format chain table, the four equations and the aggregation rules, ranking by activity, pressure and component, Exposure-against-Effect-Potential plot | **M** (was M–L) | New `scairm_impact_risk.R` and server module; new vocabulary sheet; new pressure-level and pressure × component score tables; optional workflow step | The calculation is now fully specified and small. The risk has moved to data: components and links can come from Pressure2Eco, but hazard and mechanism scores are still new expert input, and results will not be comparable with published SCAIRM numbers unless the Wageningen chain database is used | New test file (Table SM1.5 gives ready-made expected values). Existing vocabulary, diagram and network code untouched if kept as a separate table |
| C+ | **Stressor type and decision-tree guidance.** Tag each activity–pressure pair as preventable, inevitable or deliberate and show the Table 1 guidance | S (after C) | Same module, `translations_data.R` | Tagging is expert judgement | Additive |
| D | **Controls as scenarios.** Each control declares which parameter it changes (Extent, Magnitude, Hazard, Behaviour or Frequency) and by how much; report change in IR | M (after C) | `scairm_impact_risk.R`, `KB_CONTROL_PRESSURE`, `server_modules/report_generation_module.R` | The paper supplies the parameter logic (Table 1) but **no reduction factors**, and says effectiveness data are lacking. Every factor is an assumption needing sign-off | Additive tests; 133 control links need a "target parameter" column |
| E | **Import the linkage framework** from Pressure2Eco (components, pressure→component matrix, dispersive class), plus scores from Wageningen if shared, plus **Baltic scoring workbooks** in the section 2b format | S for the framework; M with scores; **M for the workbook importer** (four layouts, spelling variants, off-scale values, crosswalk) | New vocabulary sheet and link table; `server_modules/data_management_module.R` | No licence stated, so redistribution needs permission. The MSFD_SCAIRM grouping supplies most of the crosswalk. Activity→pressure links still have to be obtained as a file. Exports have some encoding damage | Additive. Becomes the first step of C, not a late phase |
| F | **Full spatial SCAIRM** | L+ | New GIS stack | Different product; data acquisition dominates | Large |

**Design consequences for option C**

- Make the central problem of a bowtie the decline of one ecosystem component. IR per component is then the natural left-hand quantity, each activity–pressure chain shows its share, and preventive controls are SCAIRM mitigation measures. The right-hand side (ecosystem services, economy, society) stays outside SCAIRM.
- Store Extent per activity and component, Dispersal and mechanism per pressure, Magnitude per activity and pressure, Hazard per pressure and component, Resilience per component. This is five small tables, not one wide one.
- Implement aggregation exactly as SM3 (sum within pressure, independent chance across pressures) and flag any pressure–component aggregate above 1 for review, as the paper does.
- Label the output "non-spatial Impact Risk (SCAIRM scoring)" and show confidence beside it.
- Keep the chain table as the stored form and derive the five tables from it. The Baltic workbooks score Extent, Magnitude and Resilience per chain, so a strict five-table store would lose their data (section 2b).
- Validate entries against the category lists on import and entry. The workbooks show what goes wrong without it: off-scale values, mixed units and zero Exposure.

## 5. Recommended path

**Blockers that remain**

1. **No spatial layer.** Only SCAIRM's first, categorical Exposure tier can be used.
2. **No hazard scores.** The receptor vocabulary and pressure→component links can be taken from Pressure2Eco, subject to permission. Hazard per pressure and component must still be scored or obtained before any IR can be computed. For Baltic cases the workbooks in section 2b narrow this: scoring is under way, but covers two to five pressures per basin and needs the unit question settled.
3. **No measure-effectiveness values** in the method itself.

The earlier blocker "primary tables not read" is closed.

**Phased plan**

- **Phase 1 (A + B, effort S–M):** cite the lineage, export impact chains, show existing scores with their SCAIRM categories. Settles the chain-level data format.
- **Phase 2 (E, then C, then C+; effort M):** for Baltic cases, start from the scoring workbooks: agree the 0.01 Hazard reading, the Frequency meaning and the Resilience rule with the scoring team, build the importer and the calculation, and return computed Impact Risk to them. This can begin before any reply from Thünen or Wageningen. In parallel, write to Thünen and Wageningen for permission to reuse the Pressure2Eco tables and for the SCAIRM Cookbook and chain scores. Then import the 42-component list (grouped to 7) and the pressure→component matrix from the MSFD_SCAIRM framework, finish the small remaining crosswalk, add the score tables, the IR calculation and aggregation, and the ranking and plot. If the scores are shared, seed hazard and dispersal from them instead of scoring from scratch.
- **Phase 3 (D, effort M):** controls as parameter changes, once someone owns the reduction factors.
- **Phase 4 (only if data arrive):** import external SCAIRM results for comparison.
- **Not recommended:** F.

## 6. Open questions for the user

1. ~~Which SCAIRM is meant?~~ **Answered 2026-12-02: Piet et al. (2023).**
2. Will you ask the authors for the North Sea chain database ("data on request") and the SCAIRM Cookbook, and for clarification of the supplement inconsistencies (high dispersal, negligible hazard, lethal-high, the vertical-extent branch)? Will you also ask Thünen (juan.cubillos@thuenen.de) for permission to reuse the Pressure2Eco tables and for the activity→pressure table as a file?
3. Do partners need IR numbers comparable with published SCAIRM results, or is a transparent ranking using SCAIRM's scoring enough?
4. Which component list: the SCAIRM list in Pressure2Eco (42 components in 7 groups, recommended for non-Baltic cases), the HELCOM list (47, Baltic-specific, includes coastal lagoons), the Symphony-based list of the Baltic workbooks (section 2b, see question 14), or a MARBEFES list? Baltic lagoon habitats may not fit the littoral/circalittoral split.
5. If the authors do not share their scores, who will score Hazard for the linked pressure–component pairs, confirm the three-level dispersal table found in the Baltic workbooks (section 2b), and set the interaction mechanism per pressure?
6. Are the proposed Frequency defaults (0.1 / 1 / 4 / 12 events per year) acceptable, or should users enter counts directly?
7. Should Impact Risk sit beside the current Likelihood × Severity matrix (recommended) or replace it?
8. Who will sign off the reduction factors for controls in option D?
9. Is spatial data available for any case-study site, and would a partner run the real SCAIRM there?
10. Which project and team own the Baltic scoring workbooks, are these the latest versions, and may the app bundle them? For Riga, which sheet is authoritative: `scoring`, `Copy of scoring` or `scoring_cleaned`?
11. In the workbooks, were Hazard and Magnitude entered as percent throughout, as the lookup tables say? Hazard 0.01 is not on the percent scale, and values of 0.1 and 1 are valid on both scales. If small values were typed as fractions, ecosystem-level results come out about three times higher.
12. What do Frequency 30, 50, 100 and 0 mean (events per year, or percent of the year), and why is habitat loss scored as intermittent?
13. Should Resilience be one value per component (Table SM1.6) or vary with the pressure, as Central scores it?
14. Should the app adopt the Symphony pressure and component lists for Baltic cases, or crosswalk them to the SCAIRM and MSFD lists? Who would approve the crosswalk?
15. How should background pressures listed under several sectors be apportioned, so that they are not summed more than once?
