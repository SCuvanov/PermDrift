List<CronTrigger> jobs = [SELECT Id, CronJobDetail.Name FROM CronTrigger WHERE CronJobDetail.Name LIKE 'Driftwatch%'];
System.debug('Found jobs: ' + jobs.size());
for(CronTrigger j : jobs) {
    System.debug('Aborting: ' + j.CronJobDetail.Name + ' id=' + j.Id);
    System.abortJob(j.Id);
}
System.debug('All Driftwatch scheduled jobs aborted.');
