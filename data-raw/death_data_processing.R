
# Keep ICD9 and 10 causes separate


# Setup
library(tidyverse)
library(aurum)
rm(list=ls())

#cprd = CPRDData$new(cprdEnv = "full-mar2026", cprdConf = "~/.aurum.yaml")

CPRDPatientOnly <- R6::R6Class("CPRDPatientOnly", inherit = AbstractCPRDConnection, public = list(
  tables = list(),
  initialize = function(...) {
    super$initialize(...)
    self$tables$patient <- tbl(self$.con, dbplyr::in_schema(self$.dataDb, "patient"))
  },
  analysis = function(name) {
    CPRDAnalysis$new(name, cprdData = self, cprdCodeSets = CPRDCodeSets$new(cprdData = self))
  }
))

cprd = CPRDPatientOnly$new(cprdEnv = "full-mar2026", cprdConf = "~/.aurum.yaml")


# Get raw death data (loaded manually into temporary_ons_death in the analysis database)
analysis = cprd$analysis("temporary")
death <- death %>% analysis$cached("ons_death")

analysis = cprd$analysis("ons_death")


# In the 2024 release this column was called pod_cod; the 2026 specification calls it pod_code
if ("pod_code" %in% colnames(death)) death <- death %>% rename(pod_cod=pod_code)


# Number of distinct patids
death %>% distinct(patid) %>% count()
#7170889

# Number with death date (will remove those without)
death %>% filter(!is.na(reg_date_of_death)) %>% distinct(patid) %>% count()
#7170825

# Remove patients not in main patient table - there are a few as we provided June 2025 IDs for linkage not March 2026
death <- death %>% semi_join(cprd$tables$patient, by="patid")

death %>% distinct(patid) %>% count()
#6236627

death %>% filter(!is.na(reg_date_of_death)) %>% distinct(patid) %>% count()
#6236570

# Choose reliable date of death for those with multiple dates, based on cprd_ddate/earliest date where cprd_ddate not available
# Ignore other data associated with incorrect dates
# Remove those with missing death date

closest <- death %>%
  filter(!is.na(reg_date_of_death)) %>%
  group_by(patid, reg_date_of_death) %>%
  summarise(id=n()) %>%
  ungroup() %>%
  group_by(patid) %>%
  mutate(count=n()) %>%
  ungroup() %>%
  filter(count>1) %>%
  inner_join((cprd$tables$patient %>% select(patid, cprd_ddate)), by="patid") %>%
  filter(!is.na(cprd_ddate)) %>%
  mutate(datediff=abs(datediff(cprd_ddate, reg_date_of_death))) %>%
  group_by(patid) %>%
  mutate(min_datediff=min(datediff, na.rm=TRUE)) %>%
  ungroup() %>% filter(datediff==min_datediff) %>%
  group_by(patid) %>%
  summarise(chosen_date=min(reg_date_of_death, na.rm=TRUE)) %>%    # if two dates are equally close, use the earlier
  analysis$cached("closest", unique_indexes="patid")

earliest <- death %>%
  filter(!is.na(reg_date_of_death)) %>%
  group_by(patid, reg_date_of_death) %>%
  summarise(id=n()) %>%
  ungroup() %>%
  group_by(patid) %>%
  mutate(count=n()) %>%
  ungroup() %>%
  filter(count>1) %>%
  inner_join((cprd$tables$patient %>% select(patid, cprd_ddate)), by="patid") %>%
  filter(is.na(cprd_ddate)) %>%
  group_by(patid) %>%
  summarise(chosen_date=min(reg_date_of_death, na.rm=TRUE)) %>%
  analysis$cached("earliest", unique_indexes="patid")

chosen_dates <- closest %>% union_all(earliest)

death_multiple_dates <- death %>%
  inner_join(chosen_dates, by="patid") %>%
  filter(chosen_date==reg_date_of_death) %>%
  select(-chosen_date) %>%
  analysis$cached("death_multiple_dates", indexes="patid")

death_single_date <- death %>%
  anti_join(death_multiple_dates, by="patid") %>%
  filter(!is.na(reg_date_of_death)) %>%
  analysis$cached("death_single_date", indexes="patid")

interim_1 <- death_multiple_dates %>%
  union_all(death_single_date) %>%
  analysis$cached("interim_1")

interim_1 %>% distinct(patid) %>% count()
# should be the same as the number with a death date above
# 6236570


# Still have multiple rows for some patients with identical reg date of death
# Variables of interest:
## 3 x POD
## ICD10 underlying cause
## ICD10 other cause
## Haven't included which are these are from which record i.e. which were recorded together


# pod_cod
## Convert all communal establishment codes (can't get lookup) to "C"
## Pivot wider to keep multiple values - max is 2
pod_cod <- interim_1 %>%
  mutate(pod_cod=ifelse(is.na(pod_cod), NA,
                        ifelse(pod_cod=="H", "H",
                               ifelse(pod_cod=="E", "E", "C")))) %>%
  filter(!is.na(pod_cod)) %>%
  group_by(patid, pod_cod) %>%
  summarise(id=n()) %>%
  ungroup() %>%
  group_by(patid) %>%
  dbplyr::window_order(pod_cod) %>%
  mutate(id=paste0("pod_cod_", row_number())) %>%
  dbplyr::window_order() %>%
  ungroup() %>%
  pivot_wider(id_cols=patid, names_from=id, values_from=pod_cod) %>%
  analysis$cached("pod_cod", unique_indexes="patid")


# pod_establishment_type
## Pivot wider to keep multiple values - max is 2
pod_establishment_site <- interim_1 %>%
  filter(!is.na(pod_establishment_type)) %>%
  group_by(patid, pod_establishment_type) %>%
  summarise(id=n()) %>%
  ungroup() %>%
  group_by(patid) %>%
  dbplyr::window_order(pod_establishment_type) %>%
  mutate(id=paste0("pod_establishment_type_", row_number())) %>%
  dbplyr::window_order() %>%
  ungroup() %>%
  pivot_wider(id_cols=patid, names_from=id, values_from=pod_establishment_type) %>%
  analysis$cached("pod_establishment_site", unique_indexes="patid")


# pod_nhs_establishment
## Rename to nhs_indicator to match lookup
## Pivot wider to keep multiple values - max is 2
nhs_indicator <- interim_1 %>%
  rename(nhs_indicator=pod_nhs_establishment) %>%
  filter(!is.na(nhs_indicator)) %>%
  group_by(patid, nhs_indicator) %>%
  summarise(id=n()) %>%
  ungroup() %>%
  group_by(patid) %>%
  dbplyr::window_order(nhs_indicator) %>%
  mutate(id=paste0("nhs_indicator_", row_number())) %>%
  dbplyr::window_order() %>%
  ungroup() %>%
  pivot_wider(id_cols=patid, names_from=id, values_from=nhs_indicator) %>%
  analysis$cached("nhs_indicator", unique_indexes="patid")


# Secondary causes of death
## Only include unique values for each patient
## Make sure ICD10 codes have decimal points (2024 data had none, 2026 may have them), then remove duplicates

icd9_secondary_causes_wide <- interim_1 %>%
  select(patid, starts_with("icd9_orig")) %>%
  pivot_longer(cols=c(starts_with("icd9_orig"))) %>%
  filter(!is.na(value)) %>%
  distinct(patid, value) %>%
  group_by(patid) %>%
  dbplyr::window_order(value) %>%
  mutate(id=paste0("cause_icd9_", row_number())) %>%
  dbplyr::window_order() %>%
  ungroup() %>%
  pivot_wider(id_cols="patid", names_from="id", values_from="value") %>%
  analysis$cached("icd9_secondary_causes_wide", unique_indexes="patid")
# max number of causes = 14

icd10_secondary_causes_wide <- interim_1 %>%
  select(patid, starts_with("s_cod_code")) %>%
  pivot_longer(cols=c(starts_with("s_cod_code"))) %>%
  filter(!is.na(value)) %>%
  mutate(value=sql("REPLACE(value, '.', '')")) %>%
  mutate(value=ifelse(nchar(value)==3, value, paste0(substr(value, 1, 3), ".", substr(value, 4, 4)))) %>%
  distinct(patid, value) %>%
  group_by(patid) %>%
  dbplyr::window_order(value) %>%
  mutate(id=paste0("cause_", row_number())) %>%
  dbplyr::window_order() %>%
  ungroup() %>%
  pivot_wider(id_cols="patid", names_from="id", values_from="value") %>%
  analysis$cached("icd10_secondary_causes_wide", unique_indexes="patid")
# max number of causes = 15


# Underlying cause of death
## Only include unique values for each patient

icd9_underlying_causes_wide <- interim_1 %>%
  select(patid, s_underlying_cod_icd9) %>%
  filter(!is.na(s_underlying_cod_icd9)) %>%
  distinct(patid, s_underlying_cod_icd9) %>%
  group_by(patid) %>%
  dbplyr::window_order(s_underlying_cod_icd9) %>%
  mutate(id=paste0("underlying_cause_icd9_", row_number())) %>%
  dbplyr::window_order() %>%
  ungroup() %>%
  pivot_wider(id_cols="patid", names_from="id", values_from="s_underlying_cod_icd9") %>%
  analysis$cached("icd9_underlying_causes_wide", unique_indexes="patid")
# max number of causes = 2
  
icd10_underlying_causes_wide <- interim_1 %>%
  select(patid, s_underlying_cod_icd10) %>%
  filter(!is.na(s_underlying_cod_icd10)) %>%
  mutate(s_underlying_cod_icd10=sql("REPLACE(s_underlying_cod_icd10, '.', '')")) %>%
  mutate(s_underlying_cod_icd10=ifelse(nchar(s_underlying_cod_icd10)==3, s_underlying_cod_icd10, paste0(substr(s_underlying_cod_icd10, 1, 3), ".", substr(s_underlying_cod_icd10, 4, 4)))) %>%
  distinct(patid, s_underlying_cod_icd10) %>%
  group_by(patid) %>%
  dbplyr::window_order(s_underlying_cod_icd10) %>%
  mutate(id=paste0("underlying_cause_", row_number())) %>%
  dbplyr::window_order() %>%
  ungroup() %>%
  pivot_wider(id_cols="patid", names_from="id", values_from="s_underlying_cod_icd10") %>%
  analysis$cached("icd10_underlying_causes_wide", unique_indexes="patid")
# max number of causes = 2


final <- interim_1 %>%
  distinct(patid, pracid, reg_date_of_death) %>%
  left_join(pod_cod, by="patid") %>%
  left_join(pod_establishment_site, by="patid") %>%
  left_join(nhs_indicator, by="patid") %>%
  left_join(icd9_secondary_causes_wide, by="patid") %>%
  left_join(icd10_secondary_causes_wide, by="patid") %>%
  left_join(icd9_underlying_causes_wide, by="patid") %>%
  left_join(icd10_underlying_causes_wide, by="patid") %>%
  analysis$cached("final", unique_indexes="patid")

final  %>% count()
# should be the same as the number with a death date above
#6236570

# Number of cause/underlying cause columns can change between releases - use these to update the index statements
colnames(final)

# manually copied into the data database via MySQL (see death_data_processing SQL script), and all columns indexed


