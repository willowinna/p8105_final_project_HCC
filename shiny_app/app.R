# Liver cancer survival explorer
# Runs on shinyapps.io or in the browser with Shinylive (webR).
# Dependencies are kept to shiny, ggplot2 and survival so the app loads quickly in webR.

library(shiny)
library(ggplot2)
library(survival)

# ---- data -------------------------------------------------------------------

liver <- as.data.frame(readRDS("liver_clean.rds"))
class(liver) <- "data.frame"

na_to <- function(x, label = "Unknown") {
  x <- as.character(x)
  x[is.na(x)] <- label
  x
}

liver$stage <- factor(
  na_to(liver$tnm_stage),
  levels = c("I", "II", "III", "IV", "Unknown")
)

liver$ps_group <- factor(
  na_to(ifelse(liver$ps >= 3, "3-4", as.character(liver$ps))),
  levels = c("0", "1", "2", "3-4", "Unknown")
)

compare_choices <- c(
  "Period" = "period",
  "Cancer type" = "cancer_type",
  "Mode of presentation" = "presentation",
  "TNM stage" = "stage",
  "Treatment intent" = "treatment_intent",
  "ECOG performance status" = "ps_group"
)

cohort_choices <- c(
  "TNM stage" = "stage",
  "Mode of presentation" = "presentation",
  "Treatment" = "treatment",
  "Treatment intent" = "treatment_intent",
  "ECOG performance status" = "ps_group",
  "Cancer type" = "cancer_type",
  "BCLC stage (HCC only)" = "hcc_bclc",
  "Etiology (HCC only)" = "etiology",
  "Surveillance effectiveness" = "surveillance_effectiveness"
)

period_colors <- c("Pre-pandemic" = "#2C7FB8", "Pandemic" = "#E6550D")

max_follow_up <- ceiling(max(liver$survival_months))

# ---- helpers ----------------------------------------------------------------

filter_data <- function(data, cancer, stage, presentation, ps, age) {
  keep <- data$cancer_type %in% cancer &
    data$stage %in% stage &
    data$presentation %in% presentation &
    data$ps_group %in% ps &
    data$age >= age[1] & data$age <= age[2]
  data[keep, , drop = FALSE]
}

prepare_groups <- function(data, by) {
  data$group <- data[[by]]
  data <- data[!is.na(data$group), , drop = FALSE]
  data$group <- droplevels(factor(data$group))
  data
}

fit_km <- function(data) {
  if (nlevels(data$group) > 1) {
    survfit(Surv(survival_months, event) ~ group, data = data)
  } else {
    survfit(Surv(survival_months, event) ~ 1, data = data)
  }
}

strata_labels <- function(strata, n, groups) {
  if (is.null(strata)) {
    rep(groups[1], n)
  } else {
    sub("^group=", "", as.character(strata))
  }
}

km_curve_data <- function(fit, data) {
  groups <- levels(data$group)
  if (is.null(fit$strata)) {
    strata <- rep(groups[1], length(fit$time))
  } else {
    strata <- sub("^group=", "", rep(names(fit$strata), fit$strata))
  }
  curve <- data.frame(
    time = fit$time,
    surv = fit$surv,
    lower = fit$lower,
    upper = fit$upper,
    n.censor = fit$n.censor,
    group = strata
  )
  start <- data.frame(
    time = 0, surv = 1, lower = 1, upper = 1, n.censor = 0,
    group = unique(strata)
  )
  curve <- rbind(start, curve)
  curve$group <- factor(curve$group, levels = groups)
  curve[order(curve$group, curve$time), ]
}

plot_km <- function(curve, show_ci, horizon) {
  p <- ggplot(curve, aes(x = time, y = surv, color = group))
  if (show_ci) {
    p <- p +
      geom_step(aes(y = lower), linetype = "dashed", alpha = 0.5, na.rm = TRUE) +
      geom_step(aes(y = upper), linetype = "dashed", alpha = 0.5, na.rm = TRUE)
  }
  p +
    geom_step(linewidth = 1) +
    geom_point(
      data = curve[curve$n.censor > 0, ],
      shape = 3, size = 2, show.legend = FALSE
    ) +
    scale_y_continuous(
      limits = c(0, 1),
      labels = function(x) paste0(round(100 * x), "%")
    ) +
    coord_cartesian(xlim = c(0, horizon)) +
    scale_color_brewer(palette = "Dark2") +
    labs(
      x = "Months from MDT discussion",
      y = "Survival probability",
      color = NULL,
      caption = "+ marks censored patients"
    ) +
    theme_minimal(base_size = 14) +
    theme(legend.position = "bottom")
}

fmt_months <- function(x) ifelse(is.na(x), "NR", sprintf("%.1f", x))
fmt_pct <- function(x) ifelse(is.na(x), "NA", sprintf("%.0f%%", 100 * x))

summary_table <- function(fit, data) {
  groups <- levels(data$group)
  tab <- summary(fit)$table
  if (is.null(dim(tab))) {
    tab <- matrix(tab, nrow = 1, dimnames = list(groups, names(tab)))
  }
  s12 <- summary(fit, times = 12, extend = TRUE)
  data.frame(
    Group = groups,
    Patients = as.integer(tab[, "records"]),
    Deaths = as.integer(tab[, "events"]),
    "Median survival, months (95% CI)" = paste0(
      fmt_months(tab[, "median"]), " (",
      fmt_months(tab[, "0.95LCL"]), " to ",
      fmt_months(tab[, "0.95UCL"]), ")"
    ),
    "12-month survival (95% CI)" = paste0(
      fmt_pct(s12$surv), " (",
      fmt_pct(s12$lower), " to ",
      fmt_pct(s12$upper), ")"
    ),
    check.names = FALSE
  )
}

risk_table <- function(fit, data, times) {
  groups <- levels(data$group)
  s <- summary(fit, times = times, extend = TRUE)
  strata <- strata_labels(s$strata, length(s$time), groups)
  wide <- tapply(s$n.risk, list(strata, s$time), sum)
  wide <- wide[groups, , drop = FALSE]
  out <- data.frame(Group = groups, check.names = FALSE)
  for (j in seq_len(ncol(wide))) {
    out[[paste0(colnames(wide)[j], " mo")]] <- as.integer(wide[, j])
  }
  out
}

logrank_p <- function(data) {
  if (nlevels(data$group) < 2) return(NA_real_)
  test <- survdiff(Surv(survival_months, event) ~ group, data = data)
  pchisq(test$chisq, df = length(test$n) - 1, lower.tail = FALSE)
}

cohort_data <- function(data, var) {
  d <- data[!is.na(data[[var]]), c("period", var), drop = FALSE]
  counts <- as.data.frame(
    table(period = d$period, level = d[[var]]),
    stringsAsFactors = TRUE
  )
  totals <- tapply(counts$Freq, counts$period, sum)
  counts$pct <- counts$Freq / totals[as.character(counts$period)]
  counts
}

cohort_test <- function(counts) {
  tab <- xtabs(Freq ~ period + level, data = counts)
  tab <- tab[rowSums(tab) > 0, colSums(tab) > 0, drop = FALSE]
  if (any(dim(tab) < 2)) return(NA_real_)
  set.seed(2026)
  fisher.test(tab, simulate.p.value = TRUE, B = 5000)$p.value
}

# ---- UI ---------------------------------------------------------------------

ui <- fluidPage(
  theme = bslib::bs_theme(version = 5, bootswatch = "flatly"),
  titlePanel("Liver Cancer Before and During COVID-19"),
  sidebarLayout(
    sidebarPanel(
      width = 3,
      h5("Select patients"),
      checkboxGroupInput(
        "cancer", "Cancer type",
        choices = levels(liver$cancer_type),
        selected = levels(liver$cancer_type),
        inline = TRUE
      ),
      checkboxGroupInput(
        "stage", "TNM stage",
        choices = levels(liver$stage),
        selected = levels(liver$stage),
        inline = TRUE
      ),
      checkboxGroupInput(
        "presentation", "Mode of presentation",
        choices = levels(liver$presentation),
        selected = levels(liver$presentation)
      ),
      checkboxGroupInput(
        "ps", "ECOG performance status",
        choices = levels(liver$ps_group),
        selected = levels(liver$ps_group),
        inline = TRUE
      ),
      sliderInput(
        "age", "Age",
        min = min(liver$age), max = max(liver$age),
        value = range(liver$age), step = 1
      ),
      helpText(textOutput("n_selected"))
    ),
    mainPanel(
      width = 9,
      tabsetPanel(
        tabPanel(
          "Survival",
          br(),
          fluidRow(
            column(
              6,
              selectInput(
                "compare", "Compare survival by",
                choices = compare_choices, selected = "period"
              )
            ),
            column(
              6,
              sliderInput(
                "horizon", "Show follow-up up to (months)",
                min = 6, max = max_follow_up, value = max_follow_up, step = 3
              )
            )
          ),
          checkboxInput("show_ci", "Show 95% confidence intervals", value = FALSE),
          plotOutput("km_plot", height = "430px"),
          p(textOutput("logrank")),
          h5("Survival summary"),
          tableOutput("km_summary"),
          h5("Number at risk"),
          tableOutput("risk"),
          helpText("NR = not reached: too few patients were followed long enough to estimate this value.")
        ),
        tabPanel(
          "Cohort comparison",
          br(),
          selectInput("cohort_var", "Variable", choices = cohort_choices),
          plotOutput("cohort_plot", height = "430px"),
          p(textOutput("cohort_note")),
          tableOutput("cohort_table")
        ),
        tabPanel(
          "About",
          br(),
          p(
            "This app uses data on all 450 patients with hepatocellular carcinoma (HCC) or",
            "intrahepatic cholangiocarcinoma (ICC) referred to the Newcastle upon Tyne",
            "hepatopancreatobiliary multidisciplinary team (MDT) in the year before the",
            "COVID-19 pandemic (March 2019 to February 2020) and in its first year",
            "(March 2020 to February 2021)."
          ),
          p(
            "Survival is measured from the first MDT discussion, with follow-up until",
            "29 November 2021. Patients still alive at the end of follow-up are censored."
          ),
          p(
            "Data source: ",
            a(
              "COVID-19 Effect on Liver Cancer Prediction Dataset (Kaggle)",
              href = "https://www.kaggle.com/datasets/fedesoriano/covid19-effect-on-liver-cancer-prediction-dataset",
              target = "_blank"
            ),
            ", from Geh et al., ",
            a(
              "COVID-19 and liver cancer: lost patients and larger tumours",
              href = "https://doi.org/10.1136/bmjgast-2021-000794",
              target = "_blank"
            ),
            ", BMJ Open Gastroenterology, 2022."
          ),
          p(
            "These comparisons are descriptive and unadjusted. For adjusted analyses, see the",
            "Survival Analysis and Regression pages of the project website."
          )
        )
      )
    )
  )
)

# ---- server -----------------------------------------------------------------

server <- function(input, output, session) {
  filtered <- reactive({
    filter_data(
      liver, input$cancer, input$stage, input$presentation, input$ps, input$age
    )
  })

  output$n_selected <- renderText({
    paste0(nrow(filtered()), " of ", nrow(liver), " patients selected")
  })

  km_data <- reactive({
    d <- prepare_groups(filtered(), input$compare)
    validate(need(
      nrow(d) >= 5,
      "Too few patients match these filters. Try selecting more groups."
    ))
    d
  })

  km_fit <- reactive(fit_km(km_data()))

  output$km_plot <- renderPlot(
    {
      plot_km(km_curve_data(km_fit(), km_data()), input$show_ci, input$horizon)
    },
    res = 96
  )

  output$logrank <- renderText({
    p <- logrank_p(km_data())
    if (is.na(p)) {
      "Only one group is present, so no log-rank test is shown."
    } else {
      paste0(
        "Log-rank test for a difference between groups: p = ",
        format.pval(p, digits = 2, eps = 0.001)
      )
    }
  })

  output$km_summary <- renderTable(
    summary_table(km_fit(), km_data()),
    align = "l"
  )

  output$risk <- renderTable(
    risk_table(km_fit(), km_data(), seq(0, 30, by = 6)),
    align = "l"
  )

  cohort <- reactive({
    validate(need(nrow(filtered()) > 0, "No patients match these filters."))
    cohort_data(filtered(), input$cohort_var)
  })

  output$cohort_plot <- renderPlot(
    {
      d <- cohort()
      validate(need(
        sum(d$Freq) > 0,
        "No recorded values for this variable among the selected patients."
      ))
      ggplot(d, aes(x = level, y = pct, fill = period)) +
        geom_col(position = position_dodge(width = 0.8), width = 0.75, na.rm = TRUE) +
        geom_text(
          aes(label = Freq),
          position = position_dodge(width = 0.8),
          vjust = -0.4, size = 4, na.rm = TRUE
        ) +
        scale_y_continuous(
          labels = function(x) paste0(round(100 * x), "%"),
          expand = expansion(mult = c(0, 0.12))
        ) +
        scale_fill_manual(values = period_colors) +
        labs(
          x = NULL,
          y = "Share of patients in each period",
          fill = NULL,
          caption = "Numbers above the bars are patient counts."
        ) +
        theme_minimal(base_size = 14) +
        theme(legend.position = "bottom")
    },
    res = 96
  )

  output$cohort_note <- renderText({
    f <- filtered()
    n_missing <- sum(is.na(f[[input$cohort_var]]))
    p <- cohort_test(cohort())
    missing_txt <- if (n_missing > 0) {
      paste0(
        n_missing,
        " selected patients have no recorded value for this variable and are not shown. "
      )
    } else {
      ""
    }
    test_txt <- if (is.na(p)) {
      ""
    } else {
      paste0(
        "Fisher's exact test for a difference between periods: p = ",
        format.pval(p, digits = 2, eps = 0.001), "."
      )
    }
    paste0(missing_txt, test_txt)
  })

  output$cohort_table <- renderTable(
    {
      d <- cohort()
      d$cell <- ifelse(
        is.nan(d$pct),
        "0",
        sprintf("%d (%.0f%%)", d$Freq, 100 * d$pct)
      )
      wide <- reshape(
        d[, c("level", "period", "cell")],
        idvar = "level", timevar = "period", direction = "wide"
      )
      names(wide) <- c("Level", sub("^cell\\.", "", names(wide)[-1]))
      wide
    },
    align = "l"
  )
}

shinyApp(ui = ui, server = server)
