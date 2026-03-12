CREATE TABLE IF NOT EXISTS `fis_robberycreator` (
  `id` int NOT NULL AUTO_INCREMENT,
  `label` varchar(100) NOT NULL,
  `robberyType` varchar(50) NOT NULL,
  `coords` longtext NOT NULL,
  `pedData` longtext DEFAULT NULL,
  `blipData` longtext DEFAULT NULL,
  `rewardData` longtext NOT NULL,
  `settings` longtext NOT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;