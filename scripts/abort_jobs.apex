List<CronTrigger> jobs = [SELECT Id, CronJobDetail.Name FROM CronTrigger WHERE CronJobDetail.Name LIKE 'PermDrift%'];
System.debug('Found jobs: ' + jobs.size());
for(CronTrigger j : jobs) {
    System.debug('Aborting: ' + j.CronJobDetail.Name + ' id=' + j.Id);
    System.abortJob(j.Id);
}
System.debug('All PermDrift scheduled jobs aborted.');
