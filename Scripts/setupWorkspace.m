projectFolder = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(projectFolder, 'ProvidedScripts'), fullfile(projectFolder, 'Scripts'));

datasetFile = fullfile(projectFolder, 'Datasets', [datasetName '.dcm']);
numberOfSections = 8;    
sectionThicknessCm = 0.5; 
overlayFramesPerSecond = 2;
patientFolder = fullfile(projectFolder, 'Results', datasetName);
outputFolder = fullfile(patientFolder, 'baseline');
resultsFile = fullfile(outputFolder, 'LeftVentricleVolumeResults.mat');

% Get dataset config data
configFile = fullfile(projectFolder, 'DatasetConfig.csv');
cfgOpts = detectImportOptions(configFile);
cfgOpts = setvartype(cfgOpts, 'Dataset', 'string');
cfgOpts = setvartype(cfgOpts, {'VolumesPerSecond', 'FirstFrame', 'LastFrame'}, 'double');
cfgTable = readtable(configFile, cfgOpts);
cfgRow = find(strcmp(strtrim(cfgTable.Dataset), string(datasetName)), 1);

if isempty(cfgRow) || ~isfinite(cfgTable.VolumesPerSecond(cfgRow)) || cfgTable.VolumesPerSecond(cfgRow) <= 0
    volumesPerSecond = [];
    clear configFile cfgOpts cfgTable cfgRow
    fprintf('No saved frame rate\n');
    return
end
volumesPerSecond = cfgTable.VolumesPerSecond(cfgRow);

if isfinite(cfgTable.FirstFrame(cfgRow)) && isfinite(cfgTable.LastFrame(cfgRow))
    volumesToUse = (cfgTable.FirstFrame(cfgRow) - 1):(cfgTable.LastFrame(cfgRow) - 1);
else
    volumesToUse = [];
end

if ~isfolder(outputFolder)
    mkdir(outputFolder);
end
clear configFile cfgOpts cfgTable cfgRow
