set role 'role_full_admin';

CREATE TABLE cprd_mar26_full_analysis.temporary_linkage_eligibility
(patid BIGINT UNSIGNED NOT NULL,
 lsoa_e TINYINT,
 hes_apc_e TINYINT,
 ons_death_e TINYINT,
 PRIMARY KEY (patid))
ENGINE=MyISAM CHARSET=latin1 COLLATE=latin1_general_ci;

LOAD DATA INFILE '/slade/DBs/mysql-files/CPRD/202604-full-dataset/linkage-data/25_005471_linkage_eligibility_aurum.txt'
INTO TABLE cprd_mar26_full_analysis.temporary_linkage_eligibility
FIELDS TERMINATED BY '\t'
LINES TERMINATED BY '\r\n'
IGNORE 1 LINES
(patid, @pracid, @linkyear, hes_apc_e, ons_death_e, lsoa_e, @sgss_e, @chess_e, @hes_op_e, @hes_ae_e, @hes_did_e, @cr_e, @sact_e, @rtds_e, @bsa_dispensing_e);

select count(*) from cprd_mar26_full_analysis.temporary_linkage_eligibility; #58612765
select count(*) from cprd_mar26_full_analysis.temporary_linkage_eligibility where lsoa_e=1; #57560738
select count(*) from cprd_mar26_full_analysis.temporary_linkage_eligibility where hes_apc_e=1; #54019411
select count(*) from cprd_mar26_full_analysis.temporary_linkage_eligibility where ons_death_e=1; #54019411
select count(*) from cprd_mar26_full_analysis.temporary_linkage_eligibility where hes_apc_e=1 and ons_death_e=1; #54019411
select count(*) from cprd_mar26_full_analysis.temporary_linkage_eligibility where lsoa_e=1 and hes_apc_e=1 and ons_death_e=1; #53754757
select count(*) from cprd_mar26_full_analysis.temporary_linkage_eligibility where lsoa_e=0 and hes_apc_e=0 and ons_death_e=0; #787373



CREATE TABLE IF NOT EXISTS cprd_mar26_full_data.patids_with_linkage
(patid BIGINT UNSIGNED NOT NULL,
hes_end_date DATE,
ons_death_end_date DATE,
PRIMARY KEY (patid))
ENGINE=MyISAM CHARSET=latin1 COLLATE=latin1_general_ci;

INSERT INTO cprd_mar26_full_data.patids_with_linkage (patid, hes_end_date, ons_death_end_date)
SELECT l.patid, '2025-03-31', '2025-05-30'
FROM cprd_mar26_full_analysis.temporary_linkage_eligibility l
INNER JOIN cprd_mar26_full_data.patient p ON p.patid = l.patid
WHERE l.hes_apc_e = 1;

SELECT COUNT(*), MIN(hes_end_date), MAX(hes_end_date),
       MIN(ons_death_end_date), MAX(ons_death_end_date)
FROM cprd_mar26_full_data.patids_with_linkage;