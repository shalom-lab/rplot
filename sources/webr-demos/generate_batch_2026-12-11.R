#!/usr/bin/env Rscript
# Batch 2026-12-11 — WebR-safe single-panel SCI-style demos
# Packages: ggplot2, dplyr, tidyr, scales, forcats, tibble (+ base)
#
# HARD RULE: NEVER add panel letter tags (A/B/C/D). Single-panel only.
# Avoid large empty margins; crop later if needed.

suppressPackageStartupMessages({
  library(ggplot2)
  library(dplyr)
  library(tidyr)
  library(scales)
  library(forcats)
  library(tibble)
})

OUT <- "/workspace/rplot/figures"
dir.create(OUT, showWarnings = FALSE, recursive = TRUE)
set.seed(20261211)

pal <- list(
  red = "#E64B35", blue = "#3C5488", cyan = "#4DBBD5",
  green = "#00A087", yellow = "#F39B7F", grey = "#7E6148",
  light = "#8491B4", soft = "#91D1C2"
)

theme_sci <- function(base_size = 12) {
  theme_classic(base_size = base_size) %+replace%
    theme(
      plot.title = element_text(face = "bold", size = base_size + 1, hjust = 0,
                                margin = margin(b = 4)),
      plot.subtitle = element_text(size = base_size - 1, colour = "grey35", hjust = 0,
                                   margin = margin(b = 6)),
      axis.title = element_text(size = base_size),
      axis.text = element_text(colour = "grey20", size = base_size - 1),
      axis.line = element_line(colour = "grey25", linewidth = 0.4),
      axis.ticks = element_line(colour = "grey25", linewidth = 0.35),
      legend.title = element_text(size = base_size - 1, face = "bold"),
      legend.text = element_text(size = base_size - 1),
      legend.background = element_blank(),
      plot.margin = margin(6, 10, 6, 6),
      strip.background = element_blank(),
      strip.text = element_text(face = "bold", size = base_size)
    )
}

save_fig <- function(p, id, w = 7.2, h = 5.4, dpi = 180) {
  path <- file.path(OUT, paste0(id, ".png"))
  ggsave(path, p, width = w, height = h, dpi = dpi, bg = "white")
  message("wrote ", path)
  invisible(path)
}

# ============================================================
# 1. Longitudinal spaghetti + group mean trajectory
# ============================================================
set.seed(11)
n_pat <- 48
visits <- c(0, 4, 8, 12, 24)
spag <- expand_grid(
  id = sprintf("P%02d", 1:n_pat),
  week = visits
) %>%
  mutate(
    arm = ifelse(as.integer(substr(id, 2, 3)) <= 24, "Active", "Placebo"),
    base = rnorm(n(), ifelse(arm == "Active", 62, 61), 8),
    drift = case_when(
      arm == "Active" ~ -0.55 * week + rnorm(n(), 0, 1.2),
      TRUE ~ -0.08 * week + rnorm(n(), 0, 1.4)
    ),
    score = pmin(100, pmax(20, base + drift))
  )
mean_tr <- spag %>%
  group_by(arm, week) %>%
  summarise(score = mean(score), .groups = "drop")

p1 <- ggplot(spag, aes(week, score, colour = arm)) +
  geom_line(aes(group = id), alpha = 0.22, linewidth = 0.45) +
  geom_line(data = mean_tr, aes(group = arm), linewidth = 1.35, alpha = 0.95) +
  geom_point(data = mean_tr, aes(group = arm), size = 2.6, stroke = 0) +
  scale_colour_manual(values = c(Active = pal$red, Placebo = pal$blue)) +
  scale_x_continuous(breaks = visits) +
  labs(
    title = "Symptom score trajectories over 24 weeks",
    subtitle = "Thin lines = patients; bold = arm means (simulated RCT)",
    x = "Week since randomization", y = "Symptom score (0–100)",
    colour = "Arm"
  ) +
  theme_sci() +
  theme(legend.position = c(0.85, 0.88))
save_fig(p1, "webr-spaghetti-visits", 7.4, 5.5)

# ============================================================
# 2. Decision curve analysis (net benefit)
# ============================================================
set.seed(22)
th <- seq(0.01, 0.60, by = 0.01)
# simulated prevalence and model discrimination
prev <- 0.28
# treat-all / treat-none / model
nb_all <- prev - (1 - prev) * th / (1 - th)
nb_none <- rep(0, length(th))
# model: higher net benefit in mid-range
sens <- 0.82; spec <- 0.78
# approximate NB for a model with fixed sens/spec across thresholds (illustrative)
nb_model <- sens * prev - (1 - spec) * (1 - prev) * th / (1 - th)
# shrink toward none at extremes for nicer curve
nb_model <- nb_model * (1 - 0.15 * abs(th - 0.25) / 0.25)
nb_model <- pmax(nb_model, -0.02)

dca <- tibble(
  threshold = rep(th, 3),
  strategy = rep(c("Treat all", "Treat none", "Risk model"), each = length(th)),
  net_benefit = c(nb_all, nb_none, nb_model)
) %>%
  mutate(strategy = factor(strategy, levels = c("Risk model", "Treat all", "Treat none")))

p2 <- ggplot(dca, aes(threshold, net_benefit, colour = strategy, linetype = strategy)) +
  geom_hline(yintercept = 0, colour = "grey75", linewidth = 0.35) +
  geom_line(linewidth = 0.95) +
  scale_colour_manual(values = c("Risk model" = pal$red, "Treat all" = pal$blue, "Treat none" = "grey40")) +
  scale_linetype_manual(values = c("Risk model" = "solid", "Treat all" = "dashed", "Treat none" = "dotted")) +
  scale_x_continuous(labels = percent_format(accuracy = 1), limits = c(0, 0.6)) +
  coord_cartesian(ylim = c(-0.02, 0.30)) +
  labs(
    title = "Decision curve: net benefit of a risk model",
    subtitle = "Compared with treat-all and treat-none strategies (simulated)",
    x = "Threshold probability", y = "Net benefit",
    colour = NULL, linetype = NULL
  ) +
  theme_sci() +
  theme(legend.position = c(0.78, 0.82))
save_fig(p2, "webr-dca-netbenefit", 7.2, 5.4)

# ============================================================
# 3. Tornado one-way sensitivity analysis
# ============================================================
set.seed(33)
torn <- tibble(
  param = c(
    "Vaccine efficacy", "Contact rate", "Infectious period",
    "R0 prior mean", "Case ascertainment", "Importation rate",
    "Latency period", "Hospitalization risk"
  ),
  low = c(0.42, 0.55, 0.48, 0.51, 0.46, 0.49, 0.52, 0.50),
  high = c(0.71, 0.68, 0.62, 0.64, 0.58, 0.57, 0.56, 0.55)
) %>%
  mutate(
    base = 0.53,
    span = high - low,
    param = fct_reorder(param, span)
  ) %>%
  pivot_longer(c(low, high), names_to = "side", values_to = "value")

p3 <- ggplot(torn, aes(value, param, colour = side)) +
  geom_vline(xintercept = 0.53, linetype = "dashed", colour = "grey45", linewidth = 0.45) +
  geom_line(aes(group = param), colour = "grey70", linewidth = 4.2, lineend = "round") +
  geom_point(size = 3.2, stroke = 0) +
  scale_colour_manual(values = c(low = pal$blue, high = pal$red),
                      labels = c(low = "Low input", high = "High input")) +
  scale_x_continuous(labels = percent_format(accuracy = 1), limits = c(0.38, 0.75)) +
  labs(
    title = "One-way sensitivity: attack rate tornado",
    subtitle = "Dashed line = base-case attack rate 53% (simulated transmission model)",
    x = "Projected attack rate", y = NULL, colour = NULL
  ) +
  theme_sci() +
  theme(legend.position = "top", axis.line.y = element_blank(), axis.ticks.y = element_blank())
save_fig(p3, "webr-tornado-sensitivity", 7.4, 5.6)

# ============================================================
# 4. Weekly epidemic curve
# ============================================================
set.seed(44)
weeks <- 1:18
cases <- round(c(
  2, 3, 5, 9, 14, 22, 38, 55, 48, 36, 28, 21, 15, 11, 8, 6, 4, 3
) * runif(18, 0.92, 1.08))
epi <- tibble(
  week = weeks,
  cases = cases,
  phase = case_when(
    week <= 6 ~ "Growth",
    week <= 10 ~ "Peak",
    TRUE ~ "Decline"
  )
)

p4 <- ggplot(epi, aes(week, cases, fill = phase)) +
  geom_col(width = 0.85, colour = "white", linewidth = 0.25) +
  scale_fill_manual(values = c(Growth = pal$cyan, Peak = pal$red, Decline = pal$blue)) +
  scale_x_continuous(breaks = weeks) +
  labs(
    title = "Weekly epidemic curve of confirmed cases",
    subtitle = "Single-wave outbreak in a closed cohort (simulated)",
    x = "Epidemiological week", y = "Confirmed cases", fill = "Phase"
  ) +
  theme_sci() +
  theme(legend.position = c(0.82, 0.82))
save_fig(p4, "webr-epicurve-weekly", 7.6, 5.3)

# ============================================================
# 5. Month × year incidence heatmap
# ============================================================
set.seed(55)
months <- month.abb
years <- 2018:2024
heat <- expand_grid(year = years, month = factor(months, levels = months)) %>%
  mutate(
    mnum = as.integer(month),
    # winter peak respiratory incidence
    base = 8 + 14 * exp(-0.5 * ((mnum - 1.5) / 2.2)^2) +
      10 * exp(-0.5 * ((mnum - 12) / 2.0)^2),
    year_effect = (year - 2018) * 0.4,
    covid_dip = ifelse(year %in% 2020:2021 & mnum %in% 3:9, -8, 0),
    rate = pmax(1, base + year_effect + covid_dip + rnorm(n(), 0, 1.5))
  )

p5 <- ggplot(heat, aes(month, factor(year), fill = rate)) +
  geom_tile(colour = "white", linewidth = 0.45) +
  scale_fill_gradientn(
    colours = c("#F7F7F7", "#FEE08B", "#F46D43", "#A50026"),
    name = "Rate\n/10万"
  ) +
  labs(
    title = "Monthly incidence heatmap of influenza-like illness",
    subtitle = "Sentinel surveillance rates by calendar month (simulated)",
    x = NULL, y = NULL
  ) +
  theme_sci() +
  theme(
    axis.line = element_blank(),
    axis.ticks = element_blank(),
    legend.position = "right"
  )
save_fig(p5, "webr-season-heatmap", 7.8, 5.2)

# ============================================================
# 6. Polar / rose seasonality of infections
# ============================================================
set.seed(66)
rose <- tibble(
  month = factor(month.abb, levels = month.abb),
  angle = (as.integer(month) - 1) * 30,
  cases = c(42, 38, 28, 18, 12, 9, 8, 10, 16, 27, 39, 45) + rnorm(12, 0, 1.5)
) %>% mutate(cases = pmax(5, round(cases)))

p6 <- ggplot(rose, aes(month, cases, fill = cases)) +
  geom_col(width = 1, colour = "white", linewidth = 0.35) +
  coord_polar(start = -pi / 12) +
  scale_fill_gradient(low = "#C6DBEF", high = "#08306B", guide = "none") +
  labs(
    title = "Seasonal rose of respiratory admissions",
    subtitle = "Average monthly counts; winter peak visible (simulated)",
    x = NULL, y = NULL
  ) +
  theme_sci() +
  theme(
    axis.line = element_blank(),
    axis.ticks = element_blank(),
    axis.text.y = element_blank(),
    panel.grid.major.y = element_line(colour = "grey90", linewidth = 0.3)
  )
save_fig(p6, "webr-polar-seasonality", 6.6, 6.4)

# ============================================================
# 7. Manual density ridges by disease stage
# ============================================================
set.seed(77)
ridge <- bind_rows(lapply(1:4, function(i) {
  tibble(
    stage = paste0("Stage ", c("I", "II", "III", "IV")[i]),
    value = rnorm(220, mean = 1.2 + 0.85 * (i - 1), sd = 0.55 + 0.08 * i)
  )
})) %>%
  mutate(stage = factor(stage, levels = paste0("Stage ", c("I", "II", "III", "IV"))))

# build ridgeline manually with geom_density + vertical offsets via facet-like stacking
dens_list <- ridge %>%
  group_split(stage) %>%
  lapply(function(df) {
    d <- density(df$value, n = 256, from = -1, to = 7)
    tibble(stage = df$stage[1], x = d$x, y = d$y / max(d$y))
  })
dens <- bind_rows(dens_list) %>%
  mutate(
    stage = factor(stage, levels = rev(levels(ridge$stage))),
    y_off = as.numeric(stage),
    ymin = y_off,
    ymax = y_off + y * 0.85
  )

p7 <- ggplot(dens, aes(x, y_off, fill = stage)) +
  geom_ribbon(aes(ymin = ymin, ymax = ymax), colour = "grey25",
              linewidth = 0.25, alpha = 0.88) +
  scale_fill_manual(values = c(
    "Stage I" = "#4DBBD5", "Stage II" = "#00A087",
    "Stage III" = "#F39B7F", "Stage IV" = "#E64B35"
  ), guide = "none") +
  scale_y_continuous(
    breaks = 1:4,
    labels = rev(paste0("Stage ", c("I", "II", "III", "IV")))
  ) +
  labs(
    title = "Circulating biomarker density by disease stage",
    subtitle = "Ridgeline densities (normalized height; simulated cohorts)",
    x = "Plasma biomarker (log10 units)", y = NULL
  ) +
  theme_sci() +
  theme(axis.line.y = element_blank(), axis.ticks.y = element_blank())
save_fig(p7, "webr-ridge-biomarker", 7.2, 5.5)

# ============================================================
# 8. Treatment × biomarker interaction
# ============================================================
set.seed(88)
biom <- seq(0, 4, length.out = 80)
inter <- bind_rows(
  tibble(arm = "Standard", biomarker = biom,
         response = 18 + 2.2 * biom + rnorm(80, 0, 0.8),
         se = 1.6),
  tibble(arm = "Experimental", biomarker = biom,
         response = 16 + 8.5 * biom - 0.6 * biom^2 + rnorm(80, 0, 0.8),
         se = 1.6)
) %>%
  mutate(
    fit = ifelse(arm == "Standard", 18 + 2.2 * biomarker,
                 16 + 8.5 * biomarker - 0.6 * biomarker^2),
    lo = fit - 1.96 * 0.9,
    hi = fit + 1.96 * 0.9
  )

# scatter of individual patients
pts <- bind_rows(
  tibble(arm = "Standard", biomarker = runif(55, 0, 4),
         response = 18 + 2.2 * biomarker + rnorm(55, 0, 4.5)),
  tibble(arm = "Experimental", biomarker = runif(55, 0, 4),
         response = 16 + 8.5 * biomarker - 0.6 * biomarker^2 + rnorm(55, 0, 4.5))
)

p8 <- ggplot() +
  geom_point(data = pts, aes(biomarker, response, colour = arm),
             alpha = 0.35, size = 1.8, stroke = 0) +
  geom_ribbon(data = inter, aes(biomarker, ymin = lo, ymax = hi, fill = arm),
              alpha = 0.18, colour = NA) +
  geom_line(data = inter, aes(biomarker, fit, colour = arm), linewidth = 1.15) +
  scale_colour_manual(values = c(Standard = pal$blue, Experimental = pal$red)) +
  scale_fill_manual(values = c(Standard = pal$blue, Experimental = pal$red), guide = "none") +
  labs(
    title = "Treatment effect modifies with biomarker level",
    subtitle = "Interaction curves with 95% bands (simulated predictive enrichment)",
    x = "Baseline biomarker (standardized)", y = "12-week response score",
    colour = "Arm"
  ) +
  theme_sci() +
  theme(legend.position = c(0.22, 0.86))
save_fig(p8, "webr-interaction-response", 7.3, 5.5)

# ============================================================
# 9. Comet / paired change arrows (pre → post)
# ============================================================
set.seed(99)
comet <- tibble(
  id = 1:36,
  arm = rep(c("Active", "Control"), each = 18),
  pre = rnorm(36, 7.2, 1.1),
  delta = ifelse(arm == "Active", rnorm(18, -1.8, 0.7), rnorm(18, -0.3, 0.65))
) %>%
  mutate(
    post = pre + delta,
    improved = post < pre
  )

p9 <- ggplot(comet, aes(colour = arm)) +
  geom_segment(aes(x = pre, xend = post, y = reorder(factor(id), pre),
                   yend = reorder(factor(id), pre)),
               linewidth = 0.7, arrow = arrow(length = unit(0.12, "cm"), type = "closed")) +
  geom_point(aes(x = pre, y = reorder(factor(id), pre)), size = 1.6, alpha = 0.7) +
  scale_colour_manual(values = c(Active = pal$red, Control = pal$blue)) +
  labs(
    title = "Paired pre→post change (comet plot)",
    subtitle = "Each arrow is one patient; leftward = improvement (simulated)",
    x = "Disease activity score", y = NULL, colour = "Arm"
  ) +
  theme_sci() +
  theme(
    axis.text.y = element_blank(),
    axis.ticks.y = element_blank(),
    axis.line.y = element_blank(),
    legend.position = "top"
  )
save_fig(p9, "webr-comet-paired", 7.0, 6.2)

# ============================================================
# 10. Protocol visit Gantt / study timeline
# ============================================================
set.seed(1010)
gantt <- tibble(
  activity = factor(c(
    "Screening", "Randomization", "Induction (w0–w4)",
    "Maintenance (w5–w24)", "Safety follow-up",
    "Primary endpoint window", "PK sampling bursts"
  ), levels = rev(c(
    "Screening", "Randomization", "Induction (w0–w4)",
    "Maintenance (w5–w24)", "Safety follow-up",
    "Primary endpoint window", "PK sampling bursts"
  ))),
  start = c(-4, 0, 0, 5, 24, 22, 0),
  end = c(0, 0.3, 4, 24, 36, 26, 8),
  kind = c("Admin", "Admin", "Treatment", "Treatment", "Follow-up", "Endpoint", "PK")
)

p10 <- ggplot(gantt, aes(y = activity, colour = kind)) +
  geom_segment(aes(x = start, xend = end, yend = activity),
               linewidth = 5.5, lineend = "round", alpha = 0.9) +
  geom_vline(xintercept = 0, linetype = "dashed", colour = "grey50", linewidth = 0.4) +
  scale_colour_manual(values = c(
    Admin = pal$light, Treatment = pal$red, `Follow-up` = pal$blue,
    Endpoint = pal$green, PK = pal$yellow
  )) +
  scale_x_continuous(breaks = c(-4, 0, 4, 8, 12, 24, 36)) +
  labs(
    title = "Clinical protocol visit and activity timeline",
    subtitle = "Gantt-style schedule from screening to safety follow-up (illustrative)",
    x = "Study week", y = NULL, colour = "Type"
  ) +
  theme_sci() +
  theme(
    axis.line.y = element_blank(),
    axis.ticks.y = element_blank(),
    legend.position = "bottom"
  )
save_fig(p10, "webr-gantt-protocol", 8.0, 5.4)

message("DONE batch 2026-12-11")
