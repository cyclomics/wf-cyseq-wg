/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    WORKFLOWS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
workflow estimate_cnv_tf {
    take:
        dedup_bam

    main:
        FilterConsensusCNV(dedup_bam)
        ReadCounter(FilterConsensusCNV.out)
        IchorCNA(ReadCounter.out)
        PlotCNA(IchorCNA.out)

    emit:
        PlotCNA.out
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    PROCESSES
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
process FilterConsensusCNV {
    container params.containers.samtools
    cpus 1
    memory 1.GB

    input:
        tuple val(sample_id), val(file_id), path(bam)

    output:
        tuple val(sample_id), val(file_id), path("${file_id}.filtered.bam"), path("${file_id}.filtered.bam.bai")

    script:
        """
        samtools view -b -q 20 -f 64 -F 3844 $bam | samtools sort -o ${file_id}.filtered.bam
        samtools index ${file_id}.filtered.bam
        """
}

process ReadCounter {
    container params.containers.ichorcna2
    cpus 4
    memory { 20.GB * task.attempt }
    errorStrategy { task.exitStatus in [137, 140] ? 'retry' : 'finish' }
    maxRetries 3

    input:
        tuple val(sample_id), val(file_id), path(bam), path(bai)
    
    output:
        tuple val(sample_id), val(file_id), path("${file_id}_readcounter.wig") 

    script:
        """
        readCounter --window 10000 --quality 20 \\
        --chromosome "chr19" \\
        ${bam} > ${file_id}_readcounter.wig;
        """
}

process IchorCNA {
    container params.containers.ichorcna2
    publishDir { "${params.output_dir}/${sample_id}/cna" }, mode: 'copy'
    cpus 4
    memory { 20.GB * task.attempt }
    errorStrategy { task.exitStatus in [137, 140] ? 'retry' : 'finish' }
    maxRetries 3

    input:
        tuple val(sample_id), val(file_id), path(rcwig)
    
    output:
        tuple val(sample_id), val(file_id), path("${file_id}_ichorCNA_output") 

    script:
        """
        mkdir -p ${file_id}_ichorCNA_output
        Rscript /opt/ichorCNA/scripts/runIchorCNA.R --id tumor_sample \\
        --WIG ${rcwig} --ploidy "c(2)" --normal "c(0.5,0.6,0.7,0.8,0.9,0.95,0.99)" --maxCN 5 \\
        --gcWig /opt/ichorCNA/inst/extdata/gc_hg38_10kb.wig \\
        --mapWig /opt/ichorCNA/inst/extdata/map_hg38_10kb.wig \\
        --centromere /opt/ichorCNA/inst/extdata/GRCh38.GCA_000001405.2_centromere_acen.txt \\
        --includeHOMD False --chrs "c('chr19')" --chrTrain "c('chr19')" --genomeBuild hg38 \\
        --estimateNormal True --estimatePloidy True --estimateScPrevalence True \\
        --libdir "/opt/ichorCNA" \\
        --scStates "c(1,3)" --txnE 0.9999 --txnStrength 10000 --outDir ${file_id}_ichorCNA_output
        """
}

process PlotCNA {
    container params.containers.alnutils
    publishDir { "${params.output_dir}/${sample_id}/cna" }, mode: 'copy'
    cpus 4
    memory { 5.GB * task.attempt }
    errorStrategy { task.exitStatus in [137, 140] ? 'retry' : 'finish' }
    maxRetries 3

    input:
        tuple val(sample_id), val(file_id), path(ichorCNA_out)
    
    output:
        tuple val(sample_id), val(file_id), path("${file_id}_CNA.html") 

    script:
        """
        ichorcna_plotly.py -i ${ichorCNA_out} -o ${file_id}_CNA.html
        """
}