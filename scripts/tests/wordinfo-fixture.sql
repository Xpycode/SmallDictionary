-- Synthetic data. IDs deliberately disagree with display order.
INSERT INTO metadata VALUES ('dictionary_sha256','fixture');
INSERT INTO entry(id,lang,headword) VALUES (1,'de','Bank'), (2,'en','bank'), (3,'de','Sitzbank');
UPDATE entry SET pos='noun', article='die' WHERE id=1;
INSERT INTO meaning VALUES (10,NULL), (11,NULL), (12,'money');
INSERT INTO entry_group VALUES (1,2,10), (1,1,11), (2,1,12), (3,1,11);
INSERT INTO term VALUES
 (11,2,'Sitzbank','ugs.','synonym'), (11,1,'Bank',NULL,'synonym'),
 (10,1,'Bankhaus',NULL,'synonym'), (12,3,'opposite',NULL,'opposite'),
 (12,1,'lender',NULL,'synonym'), (12,2,'similar',NULL,'similar');
INSERT INTO origin VALUES
 (1,2,'Second','Bank'), (1,1,'Possibly first','Bank'), (2,1,'English','bank');
