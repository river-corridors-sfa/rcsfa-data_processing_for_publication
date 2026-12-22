# ==============================================================================
#
# Pull and compile installation methods and flags from sensor data following the
# Goldman et al. (2021) reporting format.
#
# Status: Complete
#
# ==============================================================================
#
# Author: Brieanne Forbes 
# 21 June 2023
#
# ==============================================================================

library(tidyverse)
library(readxl)

rm(list=ls(all=T))

# =========================== User inputs ======================================

data_dir <- 'Z:/00_ESSDIVE/01_Study_DPs/PRT_Data_Package_v2/v2_PRT_Data_Package/PRT_Sensor_Data/'

study_code <- 'PRT'

inst_database_dir <- 'C:/Users/forb086/OneDrive - PNNL/Core Richland and Sequim Lab-Field Team - Data Generation and Files/Workflows-MethodsCodes/Methods_Codes/Installation_Methods_and_Flags.xlsx'

# ===================== read in database and find files ========================

# The workbook has fixed, known tabs and column names.
method_sheet <- 'Installation_Methods'
flag_sheet <- 'Flags'

if (!all(c(method_sheet, flag_sheet) %in% excel_sheets(inst_database_dir))) {
  stop('The expected installation-method and flags tabs were not found.')
}

installation_methods <- read_xlsx(inst_database_dir, sheet = method_sheet) %>%
  transmute(
    ID = str_squish(as.character(InstallationMethod_ID)),
    Description = str_squish(as.character(InstallationMethod_Description))
  ) %>%
  filter(!is.na(ID), ID != '') %>%
  distinct()

flags <- read_xlsx(inst_database_dir, sheet = flag_sheet) %>%
  transmute(
    ID = str_squish(as.character(Flag)),
    Description = str_squish(as.character(Description))
  ) %>%
  filter(!is.na(ID), ID != '') %>%
  distinct()

# Installation-method IDs are in the metadata rows; flags are in the Flag
# column of the actual sensor-data rows.
csv <- list.files(data_dir, pattern = '\\.csv$', full.names = TRUE,
                  recursive = TRUE, ignore.case = TRUE)

if (length(csv) == 0) {
  stop('No CSV files were found in data_dir.')
}

get_header_count <- function(file) {
  first_line <- readLines(file, n = 1, warn = FALSE, encoding = 'UTF-8')
  header_count <- str_match(first_line, 'HeaderRows_([0-9]+)')[, 2] %>%
    as.numeric()

  header_count
}

extract_installation_methods <- function(file) {
  header_count <- get_header_count(file)

  if (is.na(header_count)) {
    return(tibble(ID = character()))
  }

  metadata_count <- header_count - 3

  read_csv(file, skip = 2, n_max = metadata_count, col_names = FALSE,
           show_col_types = FALSE, progress = FALSE) %>%
    separate(X1,
             into = c('Column_Header', 'Unit', 'ID', 'Instrument_Summary'),
             sep = '; ', extra = 'merge', fill = 'right') %>%
    transmute(ID = str_squish(ID)) %>%
    filter(!is.na(ID), ID != '', !str_to_upper(ID) %in% c('N/A', 'NA'))
}

extract_flags <- function(file) {
  header_count <- get_header_count(file)

  if (is.na(header_count)) {
    return(tibble(ID = character()))
  }

  data_names <- names(read_csv(file,
                               skip = header_count - 1,
                               n_max = 0,
                               show_col_types = FALSE,
                               progress = FALSE,
                               name_repair = 'minimal'))

  if (!'Flag' %in% data_names) {
    return(tibble(ID = character()))
  }

  read_csv(file,
           skip = header_count - 1,
           col_select = all_of('Flag'),
           col_types = cols(.default = col_character()),
           show_col_types = FALSE,
           progress = FALSE) %>%
    transmute(ID = str_squish(Flag)) %>%
    separate_rows(ID, sep = '\\s*[,;|]\\s*') %>%
    filter(!is.na(ID), ID != '', !str_to_upper(ID) %in% c('N/A', 'NA', 'TRUE', 'FALSE'))
}

observed_methods <- map_dfr(csv, extract_installation_methods) %>%
  distinct(ID) %>%
  mutate(ID_Type = 'InstallationMethod_ID')

# All nonblank Flag values from all files are retained here. This includes
# repeated occurrences of the same flag across sensor records.
flag_values <- map_dfr(csv, extract_flags)

# The output is a lookup list, so repeated occurrences are reduced to one row
# per unique flag ID.
observed_flags <- flag_values %>%
  distinct(ID) %>%
  mutate(ID_Type = 'Flag')

observed_ids <- bind_rows(observed_methods, observed_flags)

lookup <- bind_rows(
  installation_methods %>% mutate(ID_Type = 'InstallationMethod_ID'),
  flags %>% mutate(ID_Type = 'Flag')
) %>%
  distinct(ID, ID_Type, .keep_all = TRUE)

filter_inst <- observed_ids %>%
  left_join(lookup, by = c('ID', 'ID_Type')) %>%
  transmute(
    InstallationMethod_ID = ID,
    ID_Type = coalesce(ID_Type, 'Unmatched'),
    InstallationMethod_Description = Description
  ) %>%
  arrange(ID_Type, InstallationMethod_ID)

outname <- paste0(data_dir, study_code, '_Installation_Methods_and_Flags.csv') 

write_csv(filter_inst, outname)




