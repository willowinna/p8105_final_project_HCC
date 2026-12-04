# p8105_final_project_HCC

Final project for P8105 Data Science I (Fall 2026), Columbia Mailman School of Public Health.

**Liver Cancer Care Before and During the COVID-19 Pandemic: Clinical Presentation, Treatment Patterns, and Survival**

Project website: <https://willowinna.github.io/p8105_final_project_HCC/>

## Team

- Xinwen Guo (xg2489)
- Yutong Li (yl6371)
- Ziang Zhang (zz3593)

## Data

[COVID-19 Effect on Liver Cancer Prediction Dataset](https://www.kaggle.com/datasets/fedesoriano/covid19-effect-on-liver-cancer-prediction-dataset) (Kaggle): 450 patients referred to a Newcastle (UK) NHS trust between March 2019 and February 2021.

## Website

The project website is an R Markdown site, rendered with `rmarkdown::render_site()` into `docs/` and published with GitHub Pages from the `analysis` branch.

- `_site.yml`: site settings and navigation bar
- `index.Rmd`: home page
- `data.Rmd`: data source and cleaning
- `eda.Rmd`: exploratory analysis
- `regression.Rmd`, `survival.Rmd`: statistical analyses
- `shiny.Rmd`: embedded Shiny app
- `report.Rmd`: full project report
- `about.Rmd`: team and roles
- `styles.css`: custom styles
- `shiny_app/`: Shiny app source
- `shinylive_app/`: exported Shiny app (see below)
- `data/`: raw and cleaned data
- `docs/`: rendered website (do not edit by hand)

Day-to-day work happens on the `analysis` branch. The `website` and `main` branches are kept in sync with it.

## Shiny App

The app source is in `shiny_app/` (`app.R` plus a copy of `data/liver_clean.rds`). It is exported with [Shinylive](https://posit-dev.github.io/r-shinylive/) so it runs entirely in the browser on GitHub Pages, embedded in `shiny.Rmd`.

To update the app after changing `shiny_app/app.R` or the cleaned data:

```r
file.copy("data/liver_clean.rds", "shiny_app/liver_clean.rds", overwrite = TRUE)
unlink("shinylive_app", recursive = TRUE)
shinylive::export("shiny_app", "shinylive_app")
rmarkdown::render_site()
```

A full `render_site()` deletes and rebuilds `docs/`, then copies `shinylive_app/` into `docs/shinylive_app/`, which is the copy the website loads. Do not edit either `shinylive_app/` folder by hand.

## Proposal

- `final_project_proposal.Rmd`: source file for the project proposal
- `final_project_proposal.md`: proposal rendered as a GitHub document
- `final_project_proposal.pdf`: the same proposal rendered as a PDF

The proposal guidelines ask for a document of half a page to one page. GitHub documents have no page breaks, so their length in pages cannot be checked. We read the one-page limit as applying to the knitted PDF, so the proposal is rendered both as a GitHub document (`.md`) and as a one-page PDF (`.pdf`) from the same `.Rmd` file.
